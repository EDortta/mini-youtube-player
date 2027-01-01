#import "AccountUI.h"
#import "GAccount.h"
#import "L10n.h"

@implementation AccountUI {
    __weak NSWindow *_window;
    NSWindow *_sheet;
    GAccount *_account;
    NSString *_name, *_code;
    NSURL *_page;
    NSArray<GEntry *> *_playlists, *_channels;
    NSUInteger _request;
    BOOL _loading;
}

- (instancetype)initWithWindow:(NSWindow *)w {
    if ((self = [super init])) { _window = w; _account = [GAccount new]; }
    return self;
}

#pragma mark Menu

- (NSMenuItem *)add:(NSString *)t action:(SEL)a to:(NSMenu *)m {
    NSMenuItem *i = [m addItemWithTitle:t action:a keyEquivalent:@""];
    i.target = self;
    return i;
}
- (void)addEntries:(NSArray<GEntry *> *)list title:(NSString *)t to:(NSMenu *)m {
    NSMenuItem *i = [m addItemWithTitle:t action:nil keyEquivalent:@""];
    if (!list.count) return;
    i.submenu = [NSMenu new];
    for (GEntry *g in list) [self add:g.title action:@selector(openEntry:) to:i.submenu].representedObject = g.playlistID;
}
- (NSMenu *)menu {
    NSMenu *m = [NSMenu new];
    if (!_account.signedIn) { [self add:L(@"Sign in with Google…") action:@selector(signIn:) to:m]; return m; }
    [m addItemWithTitle:_name ?: @"Google" action:nil keyEquivalent:@""];
    [m addItem:NSMenuItem.separatorItem];
    [self add:L(@"Liked videos") action:@selector(liked:) to:m];
    [self addEntries:_playlists title:L(@"My playlists") to:m];
    [self addEntries:_channels title:L(@"Subscriptions") to:m];
    [m addItem:NSMenuItem.separatorItem];
    [self add:L(@"Refresh") action:@selector(reload:) to:m];
    [self add:L(@"Sign out") action:@selector(signOut:) to:m];
    return m;
}
- (void)showMenuFrom:(NSView *)v {
    void (^show)(void) = ^{ [self.menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, v.bounds.size.height + 4) inView:v]; };
    if (!_account.signedIn || _name) { show(); return; }
    if (_loading) return;
    [self load:show];
}
- (void)load:(void (^)(void))then {
    _loading = YES;
    NSUInteger req = ++_request;
    self.onStatus(L(@"Loading account…"));
    [_account library:^(NSString *name, NSArray *pls, NSArray *chs, NSString *error) {
        self->_loading = NO;
        if (req != self->_request) return;
        self->_name = name; self->_playlists = pls; self->_channels = chs;
        self.onStatus(error ?: @"");
        if (then) then();
    }];
}
- (void)reload:(id)s { [self load:nil]; }

- (void)openPlaylist:(NSString *)playlistID {
    NSUInteger req = ++_request;
    self.onStatus(L(@"Loading list…"));
    [_account videosIn:playlistID completion:^(NSArray *items, NSString *error) {
        if (req != self->_request) return;
        self.onStatus(error ?: @"");
        if (items) self.onItems(items);
    }];
}
- (void)openEntry:(NSMenuItem *)i { [self openPlaylist:i.representedObject]; }
- (void)liked:(id)s { [self openPlaylist:@"LL"]; }

- (void)signOut:(id)s {
    _request++;
    _name = nil; _playlists = _channels = nil;
    [_account signOut:^{ self.onStatus(L(@"Signed out")); }];
}

#pragma mark Entrar

- (void)signIn:(id)s {
    if (!_account.configured) { [self askClient]; return; }
    self.onStatus(L(@"Contacting Google…"));
    [_account startLogin:^(NSString *code, NSURL *page) {
        self.onStatus(@"");
        self->_code = code; self->_page = page;
        [self showSheet];
    } completion:^(NSString *error) {
        [self closeSheet];
        if (error) { [self alert:L(@"Could not sign in") text:error]; self.onStatus(@""); return; }
        [self load:^{ if (self->_name) self.onStatus([NSString stringWithFormat:L(@"Signed in: %@"), self->_name]); }];
    }];
}

- (void)alert:(NSString *)title text:(NSString *)text {
    NSAlert *a = [NSAlert new];
    a.messageText = title; a.informativeText = text;
    [a beginSheetModalForWindow:_window completionHandler:nil];
}

- (void)askClient {
    NSAlert *a = [NSAlert new];
    a.messageText = L(@"One-time setup");
    a.informativeText = L(@"Google requires each app to have its own OAuth client. Create one of type “TVs and Limited Input devices” in Google Cloud, download its JSON file and choose it here.");
    [a addButtonWithTitle:L(@"Choose file…")];
    [a addButtonWithTitle:L(@"Cancel")];
    [a addButtonWithTitle:L(@"Open Google Cloud")];
    [a beginSheetModalForWindow:_window completionHandler:^(NSModalResponse r) {
        if (r == NSAlertThirdButtonReturn) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://console.cloud.google.com/auth/clients"]];
        if (r != NSAlertFirstButtonReturn) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [self chooseClient]; });
    }];
}
- (void)chooseClient {
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedFileTypes = @[@"json"];
    [p beginSheetModalForWindow:_window completionHandler:^(NSInteger r) {
        if (r != NSFileHandlingPanelOKButton) return;
        NSString *error = [self->_account importClient:p.URL];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) [self alert:L(@"Could not sign in") text:error]; else [self signIn:nil];
        });
    }];
}

- (NSTextField *)label:(NSString *)s size:(CGFloat)size frame:(NSRect)r {
    NSTextField *t = [[NSTextField alloc] initWithFrame:r];
    t.editable = NO; t.bordered = NO; t.drawsBackground = NO;
    t.alignment = NSCenterTextAlignment; t.font = [NSFont systemFontOfSize:size]; t.stringValue = s;
    [_sheet.contentView addSubview:t];
    return t;
}
- (void)showSheet {
    _sheet = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 460, 210) styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    _sheet.releasedWhenClosed = NO;
    NSString *where = [_page.host stringByAppendingString:_page.path];
    [self label:[NSString stringWithFormat:L(@"On your phone or computer, open %@ and enter this code:"), where] size:13 frame:NSMakeRect(20, 148, 420, 40)];
    NSTextField *code = [self label:_code size:34 frame:NSMakeRect(20, 92, 420, 46)];
    code.selectable = YES;
    [self label:L(@"Waiting for your authorization…") size:11 frame:NSMakeRect(20, 64, 420, 18)].textColor = NSColor.secondaryLabelColor;
    NSArray *titles = @[L(@"Cancel"), L(@"Copy code"), L(@"Open page here")];
    SEL actions[] = {@selector(cancelSheet:), @selector(copyCode:), @selector(openPage:)};
    for (int i = 0; i < 3; i++) {
        NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(14 + i * 145, 14, 142, 32)];
        b.title = titles[i]; b.bezelStyle = NSRoundedBezelStyle; b.target = self; b.action = actions[i];
        if (i == 0) b.keyEquivalent = @"\033";
        [_sheet.contentView addSubview:b];
    }
    [_window beginSheet:_sheet completionHandler:nil];
}
- (void)closeSheet {
    if (!_sheet) return;
    [_window endSheet:_sheet];
    [_sheet orderOut:nil];
    _sheet = nil; _code = nil;
}
#ifdef TESTING
- (NSWindow *)sheet { return _sheet; }
#endif
- (void)cancelSheet:(id)s { [_account cancelLogin]; [self closeSheet]; }
- (void)copyCode:(id)s {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:_code forType:NSPasteboardTypeString];
}
- (void)openPage:(id)s { [NSWorkspace.sharedWorkspace openURL:_page]; }
@end
