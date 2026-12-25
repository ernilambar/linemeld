#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <string.h>

#include "linelet_native.h"

static NSWindow *g_window = nil;
static WKWebView *g_webview = nil;
static id<NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate> g_delegate = nil;

@interface LineletAppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate>
@end

@implementation LineletAppDelegate

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    [NSApp terminate:nil];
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
    int32_t height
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
        window.minSize = NSMakeSize(640.0, 480.0);
        window.releasedWhenClosed = NO;
        window.backgroundColor = [NSColor windowBackgroundColor];
        window.delegate = delegate;

        WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
        config.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
        WKWebView *web = [[WKWebView alloc] initWithFrame:window.contentView.bounds
                                            configuration:config];
        web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        web.navigationDelegate = delegate;
        [window.contentView addSubview:web];
        [web loadRequest:[NSURLRequest requestWithURL:url]];

        [window center];
        [window makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        g_window = window;
        g_webview = web;
        [app run];
        g_webview = nil;
        g_window = nil;
        g_delegate = nil;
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
