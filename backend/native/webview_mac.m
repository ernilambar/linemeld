#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <math.h>
#include <string.h>

#include "shell_native.h"

static const CGFloat kMinWindowWidth = 640.0;
static const CGFloat kMinWindowHeight = 480.0;
static const NSTimeInterval kShowWindowTimeout = 2.0;
static NSString *const kAppearanceMessage = @"appearance";
static NSString *const kMenuStateMessage = @"menuState";

static NSWindow *g_window = nil;
static WKWebView *g_webview = nil;
static NSWindow *g_settings_window = nil;
static NSPopUpButton *g_appearance_popup = nil;
static NSString *g_appearance = @"system";
static BOOL g_can_copy = NO;
static BOOL g_can_clear = NO;
static id<NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKScriptMessageHandler> g_delegate = nil;
static shell_window_state *g_state = NULL;
static NSRect g_normal_frame;
static BOOL g_has_normal_frame = NO;
static BOOL g_state_captured = NO;
static BOOL g_checking_zoomed = NO;

static BOOL shell_window_is_fullscreen(NSWindow *window) {
    return (window.styleMask & NSWindowStyleMaskFullScreen) != 0;
}

static BOOL shell_window_is_zoomed(NSWindow *window) {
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

static BOOL shell_window_is_maximized(NSWindow *window) {
    return shell_window_is_zoomed(window) || shell_window_is_fullscreen(window);
}

static void shell_remember_normal_frame(NSWindow *window) {
    if (window == nil || shell_window_is_maximized(window)) {
        return;
    }
    g_normal_frame = window.frame;
    g_has_normal_frame = YES;
}

static void shell_capture_window_state(NSWindow *window) {
    if (g_state == NULL || g_state_captured || window == nil) {
        return;
    }
    const BOOL maximized = shell_window_is_maximized(window);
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

static BOOL shell_frame_is_reachable(NSRect frame) {
    for (NSScreen *screen in [NSScreen screens]) {
        NSRect intersection = NSIntersectionRect(frame, screen.visibleFrame);
        if (intersection.size.width >= 80.0 && intersection.size.height >= 24.0) {
            return YES;
        }
    }
    return NO;
}

static NSRect shell_constrain_frame(NSRect frame) {
    if (shell_frame_is_reachable(frame)) {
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

static BOOL shell_state_has_frame(const shell_window_state *state) {
    if (state == NULL || state->has_frame == 0) {
        return NO;
    }
    if (!isfinite(state->x) || !isfinite(state->y) || !isfinite(state->width)
        || !isfinite(state->height)) {
        return NO;
    }
    return state->width >= kMinWindowWidth && state->height >= kMinWindowHeight;
}

// Appearance values in the order of the Settings pop-up button's items.
static NSArray<NSString *> *shell_appearances(void) {
    return @[ @"system", @"light", @"dark" ];
}

static void shell_apply_appearance(NSString *appearance) {
    g_appearance = appearance;
    if ([appearance isEqualToString:@"light"]) {
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    } else if ([appearance isEqualToString:@"dark"]) {
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    } else {
        NSApp.appearance = nil;
    }
    [g_appearance_popup selectItemAtIndex:(NSInteger)[shell_appearances() indexOfObject:appearance]];
}

static void shell_stop_event_loop(void) {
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

// Drops browser-only entries (Reload, Back, ...) from the web view's context menu.
@interface ShellWebView : WKWebView
@end

@implementation ShellWebView

- (void)willOpenMenu:(NSMenu *)menu withEvent:(NSEvent *)event {
    [super willOpenMenu:menu withEvent:event];
    NSSet<NSString *> *browserItems = [NSSet setWithObjects:@"WKMenuItemIdentifierReload",
                                                            @"WKMenuItemIdentifierGoBack",
                                                            @"WKMenuItemIdentifierGoForward",
                                                            nil];
    for (NSMenuItem *item in [menu.itemArray copy]) {
        if (item.identifier != nil && [browserItems containsObject:item.identifier]) {
            [menu removeItem:item];
        }
    }
}

@end

@interface ShellAppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKScriptMessageHandler>
@end

@implementation ShellAppDelegate

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return NO;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    (void)sender;
    shell_capture_window_state(g_window);
    shell_stop_event_loop();
    return NSTerminateCancel;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    shell_capture_window_state(g_window);
}

- (void)windowWillClose:(NSNotification *)notification {
    shell_capture_window_state((NSWindow *)notification.object);
    shell_stop_event_loop();
}

- (void)windowDidMove:(NSNotification *)notification {
    shell_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowDidResize:(NSNotification *)notification {
    shell_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowWillEnterFullScreen:(NSNotification *)notification {
    shell_remember_normal_frame((NSWindow *)notification.object);
}

- (void)windowDidExitFullScreen:(NSNotification *)notification {
    shell_remember_normal_frame((NSWindow *)notification.object);
}

- (NSRect)windowWillUseStandardFrame:(NSWindow *)window defaultFrame:(NSRect)newFrame {
    if (!g_checking_zoomed) {
        shell_remember_normal_frame(window);
    }
    return newFrame;
}

- (void)dispatchWebEvent:(NSString *)name {
    NSString *script =
        [NSString stringWithFormat:@"window.dispatchEvent(new Event('%@'))", name];
    [g_webview evaluateJavaScript:script completionHandler:nil];
}

- (void)showSettings:(id)sender {
    (void)sender;
    if (g_settings_window == nil) {
        NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        [popup addItemsWithTitles:@[ @"System", @"Light", @"Dark" ]];
        popup.target = self;
        popup.action = @selector(appearanceChanged:);
        popup.accessibilityLabel = @"Appearance";
        g_appearance_popup = popup;
        [popup selectItemAtIndex:(NSInteger)[shell_appearances() indexOfObject:g_appearance]];

        NSStackView *row = [NSStackView
            stackViewWithViews:@[ [NSTextField labelWithString:@"Appearance:"], popup ]];
        row.alignment = NSLayoutAttributeFirstBaseline;
        row.translatesAutoresizingMaskIntoConstraints = NO;

        NSWindow *window =
            [[NSWindow alloc] initWithContentRect:NSMakeRect(0.0, 0.0, 360.0, 80.0)
                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
        window.title = @"Settings";
        window.releasedWhenClosed = NO;
        NSView *content = window.contentView;
        [content addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],
            [row.centerYAnchor constraintEqualToAnchor:content.centerYAnchor],
        ]];
        [window center];
        g_settings_window = window;
    }
    [g_settings_window makeKeyAndOrderFront:nil];
}

// The page owns and saves settings; it posts the new value back to apply it.
- (void)appearanceChanged:(NSPopUpButton *)sender {
    NSString *appearance = shell_appearances()[(NSUInteger)sender.indexOfSelectedItem];
    NSString *script = [NSString
        stringWithFormat:@"window.dispatchEvent(new CustomEvent('set-appearance', { detail: '%@' }))",
                         appearance];
    [g_webview evaluateJavaScript:script completionHandler:nil];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    if (menuItem.action == @selector(copyResult:)) {
        return g_can_copy;
    }
    if (menuItem.action == @selector(clearInput:)) {
        return g_can_clear;
    }
    return YES;
}

- (void)copyResult:(id)sender {
    (void)sender;
    [self dispatchWebEvent:@"copy-result"];
}

- (void)clearInput:(id)sender {
    (void)sender;
    [self dispatchWebEvent:@"clear-input"];
}

- (void)showWindow {
    if (g_window == nil || g_window.visible || g_window.miniaturized) {
        return;
    }
    [g_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

// The page reports its appearance once settings load, so the window first
// appears with content and in the right colors.
- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    (void)userContentController;
    if ([message.name isEqualToString:kMenuStateMessage]) {
        if ([message.body isKindOfClass:[NSDictionary class]]) {
            g_can_copy = [message.body[@"canCopy"] boolValue];
            g_can_clear = [message.body[@"canClear"] boolValue];
        }
        return;
    }
    if ([shell_appearances() containsObject:message.body]) {
        shell_apply_appearance(message.body);
    }
    [self showWindow];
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

static void install_menus(NSString *title, ShellAppDelegate *delegate) {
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

    NSMenuItem *fileItem = [[NSMenuItem alloc] init];
    [menubar addItem:fileItem];
    NSMenu *fileMenu = [[NSMenu alloc] initWithTitle:@"File"];
    [fileMenu addItemWithTitle:@"Close Window"
                        action:@selector(performClose:)
                 keyEquivalent:@"w"];
    fileItem.submenu = fileMenu;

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
    [editMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *copyResult = [editMenu addItemWithTitle:@"Copy Result"
                                                 action:@selector(copyResult:)
                                          keyEquivalent:@"\r"];
    copyResult.target = delegate;
    NSMenuItem *clearInput = [editMenu addItemWithTitle:@"Clear Lines"
                                                 action:@selector(clearInput:)
                                          keyEquivalent:@"k"];
    clearInput.target = delegate;
    editItem.submenu = editMenu;

    NSMenuItem *viewItem = [[NSMenuItem alloc] init];
    [menubar addItem:viewItem];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];
    NSMenuItem *fullScreen = [viewMenu addItemWithTitle:@"Enter Full Screen"
                                                 action:@selector(toggleFullScreen:)
                                          keyEquivalent:@"f"];
    fullScreen.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    viewItem.submenu = viewMenu;

    NSMenuItem *windowItem = [[NSMenuItem alloc] init];
    [menubar addItem:windowItem];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    [windowMenu addItemWithTitle:@"Minimize"
                          action:@selector(performMiniaturize:)
                   keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Zoom" action:@selector(performZoom:) keyEquivalent:@""];
    [windowMenu addItem:[NSMenuItem separatorItem]];
    [windowMenu addItemWithTitle:@"Bring All to Front"
                          action:@selector(arrangeInFront:)
                   keyEquivalent:@""];
    windowItem.submenu = windowMenu;
    NSApp.windowsMenu = windowMenu;
}

int32_t shell_webview_open(
    const uint8_t *url_bytes,
    size_t url_len,
    const uint8_t *title_bytes,
    size_t title_len,
    int32_t width,
    int32_t height,
    shell_window_state *state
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
        ShellAppDelegate *delegate = [[ShellAppDelegate alloc] init];
        app.delegate = delegate;
        g_delegate = delegate;
        g_state = state;
        g_state_captured = NO;
        g_has_normal_frame = NO;
        NSWindow.allowsAutomaticWindowTabbing = NO;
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
        window.titlebarAppearsTransparent = YES;
        window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
        window.delegate = delegate;

        const BOOL restore_frame = shell_state_has_frame(state);
        if (restore_frame) {
            NSRect saved = NSMakeRect(
                (CGFloat)state->x,
                (CGFloat)state->y,
                (CGFloat)state->width,
                (CGFloat)state->height
            );
            [window setFrame:shell_constrain_frame(saved) display:NO];
        }

        WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
        config.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
        [config.userContentController addScriptMessageHandler:delegate name:kAppearanceMessage];
        [config.userContentController addScriptMessageHandler:delegate name:kMenuStateMessage];
        ShellWebView *web = [[ShellWebView alloc] initWithFrame:window.contentView.bounds
                                                  configuration:config];
        // Let the window background show through; WKWebView has no public property for this.
        [web setValue:@NO forKey:@"drawsBackground"];
        web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        web.navigationDelegate = delegate;
        [window.contentView addSubview:web];
        window.initialFirstResponder = web;
        [web loadRequest:[NSURLRequest requestWithURL:url]];

        if (!restore_frame) {
            [window center];
        }
        shell_remember_normal_frame(window);
        if (state != NULL && state->maximized != 0) {
            [window zoom:nil];
        }
        g_window = window;
        g_webview = web;
        // Show the window even if the page never reports in.
        [delegate performSelector:@selector(showWindow) withObject:nil afterDelay:kShowWindowTimeout];
        [app run];
        [NSObject cancelPreviousPerformRequestsWithTarget:delegate];
        shell_capture_window_state(g_window);
        g_webview = nil;
        g_window = nil;
        [g_settings_window close];
        g_settings_window = nil;
        g_appearance_popup = nil;
        g_delegate = nil;
        g_state = NULL;
        g_has_normal_frame = NO;
        g_state_captured = NO;
    }
    return 0;
}

uint64_t shell_resource_copy(uint8_t *out, size_t out_len) {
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
