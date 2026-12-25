#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <math.h>
#include <string.h>

#include "linelet_native.h"

static const CGFloat kMinWindowWidth = 640.0;
static const CGFloat kMinWindowHeight = 480.0;

static NSWindow *g_window = nil;
static WKWebView *g_webview = nil;
static id<NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate> g_delegate = nil;
static linelet_window_state *g_state = NULL;
static NSRect g_normal_frame;
static BOOL g_has_normal_frame = NO;
static BOOL g_state_captured = NO;
static BOOL g_checking_zoomed = NO;

static BOOL linelet_window_is_fullscreen(NSWindow *window) {
    return (window.styleMask & NSWindowStyleMaskFullScreen) != 0;
}

static BOOL linelet_window_is_zoomed(NSWindow *window) {
    // AppKit may ask the delegate for the standard frame while evaluating
    // isZoomed, so guard the query to keep the delegate from re-entering.
    if (g_checking_zoomed) {
        return NO;
    }
    g_checking_zoomed = YES;
    const BOOL zoomed = [window isZoomed];
    g_checking_zoomed = NO;
    return zoomed;
}

static BOOL linelet_window_is_maximized(NSWindow *window) {
    return linelet_window_is_zoomed(window) || linelet_window_is_fullscreen(window);
}

static void linelet_remember_normal_frame(NSWindow *window) {
    if (window == nil || linelet_window_is_maximized(window)) {
        return;
    }
    g_normal_frame = window.frame;
    g_has_normal_frame = YES;
}

static void linelet_capture_window_state(NSWindow *window) {
    if (g_state == NULL || g_state_captured || window == nil) {
        return;
    }
    const BOOL maximized = linelet_window_is_maximized(window);
    NSRect frame = window.frame;
    if (maximized && g_has_normal_frame) {
        frame = g_normal_frame;
    }
    g_state->x = (double)frame.origin.x;
    g_state->y = (double)frame.origin.y;
    g_state->width = (double)frame.size.width;
    g_state->height = (double)frame.size.height;
    g_state->maximized = maximized ? 1 : 0;
    g_state->has_frame = 1;
    g_state_captured = YES;
}

static BOOL linelet_frame_is_reachable(NSRect frame) {
    for (NSScreen *screen in [NSScreen screens]) {
        NSRect intersection = NSIntersectionRect(frame, screen.visibleFrame);
        if (intersection.size.width >= 80.0 && intersection.size.height >= 24.0) {
            return YES;
        }
    }
    return NO;
}

static NSRect linelet_constrain_frame(NSRect frame) {
    if (linelet_frame_is_reachable(frame)) {
        return frame;
    }
    NSScreen *screen = [NSScreen mainScreen];
    if (screen == nil) {
        NSArray<NSScreen *> *screens = [NSScreen screens];
        if (screens.count == 0) {
            return frame;
        }
        screen = screens[0];
    }
    NSRect visible = screen.visibleFrame;
    CGFloat width = frame.size.width;
    CGFloat height = frame.size.height;
    if (width > visible.size.width) {
        width = visible.size.width;
    }
    if (height > visible.size.height) {
        height = visible.size.height;
    }
    return NSMakeRect(
        visible.origin.x + (visible.size.width - width) * 0.5,
        visible.origin.y + (visible.size.height - height) * 0.5,
        width,
        height
    );
}

static BOOL linelet_state_has_frame(const linelet_window_state *state) {
    if (state == NULL || state->has_frame == 0) {
        return NO;
    }
    if (!isfinite(state->x) || !isfinite(state->y) || !isfinite(state->width)
        || !isfinite(state->height)) {
        return NO;
    }
    return state->width >= kMinWindowWidth && state->height >= kMinWindowHeight;
}

static void linelet_stop_event_loop(void) {
    // Break out of `[NSApp run]` instead of letting AppKit terminate the process,
    // so the Blood caller gets the final frame and can persist it before exiting.
    [NSApp stop:nil];
    NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                       location:NSZeroPoint
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:0
                                        context:nil
                                        subtype:0
                                          data1:0
                                          data2:0];
    [NSApp postEvent:wake atStart:YES];
}

@interface LineletAppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate>
@end

@implementation LineletAppDelegate

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return NO;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    (void)sender;
    linelet_capture_window_state(g_window);
    linelet_stop_event_loop();
    return NSTerminateCancel;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    linelet_capture_window_state(g_window);
}

- (void)windowWillClose:(NSNotification *)notification {
    linelet_capture_window_state((NSWindow *)notification.object);
    linelet_stop_event_loop();
}

- (void)windowDidMove:(NSNotification *)notification {
    linelet_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowDidResize:(NSNotification *)notification {
    linelet_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowWillEnterFullScreen:(NSNotification *)notification {
    linelet_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowDidExitFullScreen:(NSNotification *)notification {
    linelet_remember_normal_frame((NSWindow *)notification.object);
}

- (NSRect)windowWillUseStandardFrame:(NSWindow *)window defaultFrame:(NSRect)newFrame {
    if (!g_checking_zoomed) {
        linelet_remember_normal_frame(window);
    }
    return newFrame;
}

- (void)showSettings:(id)sender {
    (void)sender;
    if (g_webview == nil) {
        return;
    }
    [g_webview evaluateJavaScript:@"window.dispatchEvent(new Event('linelet:open-settings'))"
                 completionHandler:^(id result, NSError *error) {
                   (void)result;
                   (void)error;
                 }];
}

- (void)webView:(WKWebView *)webView
    decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
                    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    (void)webView;
    NSURL *url = navigationAction.request.URL;
    if (url == nil) {
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }
    NSString *scheme = url.scheme.lowercaseString;
    NSString *host = url.host.lowercaseString;
    BOOL isHttp = [scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"];
    BOOL isLocal = [host isEqualToString:@"127.0.0.1"] || [host isEqualToString:@"localhost"];
    if (isHttp && !isLocal) {
        [[NSWorkspace sharedWorkspace] openURL:url];
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

@end

static void install_menus(NSString *title, LineletAppDelegate *delegate) {
    NSMenu *menubar = [[NSMenu alloc] init];
    [NSApp setMainMenu:menubar];

    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    [menubar addItem:appItem];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:title];
    NSMenuItem *aboutItem = [appMenu addItemWithTitle:[@"About " stringByAppendingString:title]
                                                action:@selector(orderFrontStandardAboutPanel:)
                                         keyEquivalent:@""];
    aboutItem.target = NSApp;
    [appMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *settingsItem = [appMenu addItemWithTitle:@"Settings…"
                                                   action:@selector(showSettings:)
                                            keyEquivalent:@","];
    settingsItem.target = delegate;
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:[@"Hide " stringByAppendingString:title]
                       action:@selector(hide:)
                keyEquivalent:@"h"];
    NSMenuItem *hideOthers = [appMenu addItemWithTitle:@"Hide Others"
                                                action:@selector(hideOtherApplications:)
                                         keyEquivalent:@"h"];
    hideOthers.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
    [appMenu addItemWithTitle:@"Show All"
                       action:@selector(unhideAllApplications:)
                keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:[@"Quit " stringByAppendingString:title]
                       action:@selector(terminate:)
                keyEquivalent:@"q"];
    appItem.submenu = appMenu;

    NSMenuItem *editItem = [[NSMenuItem alloc] init];
    [menubar addItem:editItem];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
    [editMenu addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    NSMenuItem *redo = [editMenu addItemWithTitle:@"Redo"
                                           action:@selector(redo:)
                                    keyEquivalent:@"z"];
    redo.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    [editMenu addItem:[NSMenuItem separatorItem]];
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [editMenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    editItem.submenu = editMenu;
}

int32_t linelet_webview_open(
    const uint8_t *url_bytes,
    size_t url_len,
    const uint8_t *title_bytes,
    size_t title_len,
    int32_t width,
    int32_t height,
    linelet_window_state *state
) {
    if (url_bytes == NULL || url_len == 0 || title_bytes == NULL || title_len == 0) {
        return 2;
    }
    if (![NSThread isMainThread]) {
        return 3;
    }
    @autoreleasepool {
        NSString *url_string = [[NSString alloc] initWithBytes:url_bytes
                                                        length:url_len
                                                      encoding:NSUTF8StringEncoding];
        NSURL *url = url_string != nil ? [NSURL URLWithString:url_string] : nil;
        if (url == nil) {
            return 4;
        }
        NSString *title = [[NSString alloc] initWithBytes:title_bytes
                                                   length:title_len
                                                 encoding:NSUTF8StringEncoding];
        if (title == nil) {
            return 4;
        }

        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        LineletAppDelegate *delegate = [[LineletAppDelegate alloc] init];
        app.delegate = delegate;
        g_delegate = delegate;
        g_state = state;
        g_state_captured = NO;
        g_has_normal_frame = NO;
        install_menus(title, delegate);

        const CGFloat w = width > 320 ? (CGFloat)width : 960.0;
        const CGFloat h = height > 240 ? (CGFloat)height : 640.0;
        NSRect frame = NSMakeRect(0.0, 0.0, w, h);
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
            | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:frame
                                                       styleMask:style
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        window.title = title;
        window.minSize = NSMakeSize(kMinWindowWidth, kMinWindowHeight);
        window.releasedWhenClosed = NO;
        window.backgroundColor = [NSColor windowBackgroundColor];
        window.delegate = delegate;

        const BOOL restore_frame = linelet_state_has_frame(state);
        if (restore_frame) {
            NSRect saved = NSMakeRect(
                (CGFloat)state->x,
                (CGFloat)state->y,
                (CGFloat)state->width,
                (CGFloat)state->height
            );
            [window setFrame:linelet_constrain_frame(saved) display:NO];
        }

        WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
        config.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
        WKWebView *web = [[WKWebView alloc] initWithFrame:window.contentView.bounds
                                            configuration:config];
        web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        web.navigationDelegate = delegate;
        [window.contentView addSubview:web];
        [web loadRequest:[NSURLRequest requestWithURL:url]];

        if (!restore_frame) {
            [window center];
        }
        linelet_remember_normal_frame(window);
        if (state != NULL && state->maximized != 0) {
            [window zoom:nil];
        }
        g_window = window;
        g_webview = web;
        [window makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        [app run];
        linelet_capture_window_state(g_window);
        g_webview = nil;
        g_window = nil;
        g_delegate = nil;
        g_state = NULL;
        g_has_normal_frame = NO;
        g_state_captured = NO;
    }
    return 0;
}

uint64_t linelet_resource_copy(uint8_t *out, size_t out_len) {
    if (out == NULL || out_len == 0) {
        return 0;
    }
    @autoreleasepool {
        NSString *dist_dir = nil;
        NSBundle *bundle = [NSBundle mainBundle];
        NSString *bundle_path = bundle.bundlePath;
        if (bundle_path != nil && [bundle_path hasSuffix:@".app"]) {
            NSString *resources = bundle.resourcePath;
            if (resources != nil && resources.length > 0) {
                dist_dir = [resources stringByAppendingPathComponent:@"dist"];
            }
        }
        if (dist_dir == nil) {
            char exe[PATH_MAX];
            uint32_t size = (uint32_t)sizeof(exe);
            if (_NSGetExecutablePath(exe, &size) == 0) {
                NSString *exe_path = [NSString stringWithUTF8String:exe];
                if (exe_path != nil) {
                    dist_dir = [[exe_path stringByDeletingLastPathComponent]
                        stringByAppendingPathComponent:@"dist"];
                }
            }
        }
        if (dist_dir == nil) {
            return 0;
        }
        const char *utf8 = dist_dir.UTF8String;
        if (utf8 == NULL) {
            return 0;
        }
        const size_t len = strlen(utf8);
        if (len + 1 > out_len) {
            return 0;
        }
        memcpy(out, utf8, len + 1);
        return (uint64_t)len;
    }
}
