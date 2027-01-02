#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import <sys/resource.h>
#import "YTLink.h"
#import "YTStream.h"
#import "YTCaptions.h"
#import "CaptionView.h"
#import "YTList.h"
#import "Sidebar.h"
#import "Icons.h"
#import "AccountUI.h"
#import "RemoteUI.h"
#import "L10n.h"

static NSString *Clock(double s) {
    if (!isfinite(s) || s < 0) s = 0;
    long t = (long)s;
    return t >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", t / 3600, t / 60 % 60, t % 60]
                     : [NSString stringWithFormat:@"%ld:%02ld", t / 60, t % 60];
}

static void Later(double s, dispatch_block_t b);
static const CGFloat kTop = 40, kBottom = 64; // altura das barras

@interface VideoView : NSView
@property (nonatomic, readonly) AVPlayerLayer *playerLayer;
@property (nonatomic, copy) void (^onClick)(void);
@end
@implementation VideoView
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        _playerLayer = [AVPlayerLayer layer];
        _playerLayer.backgroundColor = CGColorGetConstantColor(kCGColorBlack);
        self.layer = _playerLayer;
        self.wantsLayer = YES;
    }
    return self;
}
- (BOOL)acceptsFirstResponder { return YES; }
- (void)mouseDown:(NSEvent *)e {
    [self.window makeFirstResponder:self];
    if (e.clickCount == 2) [self.window toggleFullScreen:nil];
    else if (self.onClick) self.onClick();
}
@end

// Avisa quando o texto muda, para dividir a linha com o nome do canal.
@interface StatusField : NSTextField
@property (nonatomic, copy) void (^onText)(void);
@end
@implementation StatusField
- (void)setStringValue:(NSString *)s { [super setStringValue:s]; if (self.onText) self.onText(); }
@end

@interface App : NSObject <NSApplicationDelegate, NSWindowDelegate, AVAssetResourceLoaderDelegate>
@end

@implementation App {
    NSWindow *_window;
    NSTextField *_field, *_time, *_title, *_channel;
    StatusField *_status;           // ocupa a linha do canal enquanto houver mensagem
    NSUInteger _statusChange;
    VideoView *_video;
    Sidebar *_side;
    NSButton *_sideButton, *_autoButton;
    NSSlider *_seek, *_volume;
    NSButton *_play;
    NSPopUpButton *_quality;
    NSPasteboard *_board;
    AccountUI *_account;
    RemoteUI *_remote;
    NSButton *_remoteButton;
    NSUInteger _listVersion; // muda a cada troca da coluna, para o celular recarregá-la
    BOOL _remoteSearch;      // pesquisa vinda do celular: os resultados aparecem nele, sem cobrir a tela cheia
    AVPlayer *_player;
    AVPlayerItem *_item;
    YTStream *_stream;
    CaptionView *_caption;
    YTCaptions *_cues;              // da legenda atual; nil = desligada ou ainda carregando
    NSString *_captionID, *_audioID;
    id _captionTimer;               // observador do AVPlayer; só existe com legenda
    NSButton *_ccButton;
    NSUInteger _tracksVersion;      // muda a cada vídeo, para o celular recarregar as faixas
    NSString *_videoID, *_playlist;
    double _pendingStart;   // posição a aplicar quando o item ficar pronto
    NSUInteger _request, _listRequest; // descartam respostas de pedidos antigos
    BOOL _dragging, _retried, _wantsPlay, _ready;
    BOOL _loading;                  // entre pedir o vídeo e poder tocá-lo; aí vale _wantsPlay
    BOOL _isPlaylist;               // a coluna mostra uma lista, não uma pesquisa
    BOOL _fullScreen, _sideWindow, _sideFull; // coluna visível em janela / em tela cheia (começa oculta)
    BOOL _autoSearch, _autoList;    // tocar o próximo ao terminar, em pesquisas / em listas
    BOOL _advanced;                 // o vídeo atual foi aberto pelo auto-play
    id<NSObject> _awake;
    NSView *_bar, *_ctl;            // barras de cima e de baixo; em tela cheia ficam sobre o vídeo e somem
    NSTimer *_barTimer;             // só existe em tela cheia
    CFAbsoluteTime _barSeen, _ctlSeen;
    NSPoint (^_mouse)(void);        // posição simulada do mouse (autoteste)
}

#pragma mark Interface

- (NSButton *)button:(NSString *)title icon:(NSImage *)icon action:(SEL)a tip:(NSString *)tip x:(CGFloat)x width:(CGFloat)w in:(NSView *)v {
    NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x, 6, w, 28)];
    b.title = title; b.bezelStyle = NSRoundedBezelStyle; b.target = self; b.action = a; b.toolTip = tip;
    b.image = icon; b.imagePosition = title.length ? NSImageLeft : NSImageOnly;
    b.accessibilityLabel = tip;
    b.refusesFirstResponder = YES;
    [v addSubview:b];
    return b;
}

// Ligado = ícone e texto no azul do sistema; o fundo continua o de um botão comum.
- (void)mark:(NSButton *)b icon:(NSImage *)icon on:(BOOL)on {
    b.image = on ? IconTinted(icon) : icon;
    b.accessibilityValue = @(on);
    if (!b.title.length) return;
    NSString *title = b.title;
    b.title = title; // volta ao estilo padrão (inclusive o de desativado)
    if (!on) return;
    NSMutableAttributedString *t = [b.attributedTitle mutableCopy];
    [t addAttribute:NSForegroundColorAttributeName value:OnColor() range:NSMakeRange(0, t.length)];
    b.attributedTitle = t;
}

- (NSTextField *)label:(NSRect)r in:(NSView *)v {
    return [self style:[[NSTextField alloc] initWithFrame:r] in:v];
}
- (id)style:(NSTextField *)t in:(NSView *)v {
    t.editable = NO; t.bordered = NO; t.drawsBackground = NO;
    t.font = [NSFont systemFontOfSize:12];
    [v addSubview:t];
    return t;
}

- (void)buildWindow {
    const CGFloat W = 906, H = 584, top = kTop, bottom = kBottom;
    _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, W, H)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
        backing:NSBackingStoreBuffered defer:NO];
    _window.title = @"MiniTube";
    _window.releasedWhenClosed = NO;
    _window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    _window.contentMinSize = NSMakeSize(W, 360);
    _window.delegate = self;
    NSView *c = _window.contentView;

    NSView *bar = [[NSView alloc] initWithFrame:NSMakeRect(0, H - top, W, top)];
    bar.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    _bar = bar;
    _field = [[NSTextField alloc] initWithFrame:NSMakeRect(10, 9, W - 206, 22)];
    _field.placeholderString = L(@"Paste a YouTube URL or type a search");
    _field.autoresizingMask = NSViewWidthSizable;
    _field.target = self; _field.action = @selector(openField:);
    _field.cell.scrollable = YES; _field.cell.wraps = NO;
    ((NSTextFieldCell *)_field.cell).sendsActionOnEndEditing = NO;
    [bar addSubview:_field];
    [self button:L(@"Open") icon:IconImage(IconSearch) action:@selector(openField:) tip:L(@"Open the URL or search") x:W - 190 width:88 in:bar].autoresizingMask = NSViewMinXMargin;
    [self button:@"" icon:IconImage(IconPerson) action:@selector(accountMenu:) tip:L(@"Google account (optional)") x:W - 102 width:50 in:bar].autoresizingMask = NSViewMinXMargin;
    _remoteButton = [self button:@"" icon:IconImage(IconPhone) action:@selector(remoteControl:) tip:L(@"Control from your phone") x:W - 54 width:50 in:bar];
    _remoteButton.autoresizingMask = NSViewMinXMargin;

    _video = [[VideoView alloc] initWithFrame:NSMakeRect(0, bottom, W, H - top - bottom)];
    _video.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    __weak App *weakSelf = self;
    _video.onClick = ^{ [weakSelf togglePlay:nil]; };
    [c addSubview:_video];
    _caption = [[CaptionView alloc] initWithFrame:NSZeroRect];
    _caption.style = [self captionStyle];
    [_video addSubview:_caption];
    _video.postsFrameChangedNotifications = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(layoutCaption) name:NSViewFrameDidChangeNotification object:_video];
    _side = [[Sidebar alloc] initWithFrame:NSMakeRect(W - 270, bottom, 270, H - top - bottom)];
    _side.autoresizingMask = NSViewMinXMargin | NSViewHeightSizable;
    _side.hidden = YES;
    _side.onPick = ^(NSInteger i) { [weakSelf playItem:i]; };
    [c addSubview:_side];

    NSView *ctl = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, W, bottom)];
    ctl.autoresizingMask = NSViewWidthSizable | NSViewMaxYMargin;
    _ctl = ctl;
    for (NSView *v in @[bar, ctl]) { // depois do vídeo e com camada própria, para ficarem por cima dele
        v.wantsLayer = YES;
        v.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
        [c addSubview:v];
    }
    _seek = [[NSSlider alloc] initWithFrame:NSMakeRect(10, 38, W - 150, 20)];
    _seek.autoresizingMask = NSViewWidthSizable; _seek.target = self; _seek.action = @selector(seekSlider:);
    _seek.continuous = YES; _seek.enabled = NO; _seek.refusesFirstResponder = YES;
    [ctl addSubview:_seek];
    _time = [self label:NSMakeRect(W - 136, 38, 130, 18) in:ctl];
    _time.autoresizingMask = NSViewMinXMargin; _time.alignment = NSRightTextAlignment;

    _play = [self button:@"" icon:IconImage(IconPlay) action:@selector(togglePlay:) tip:L(@"Play / pause (space)") x:4 width:50 in:ctl];
    [self button:@"10" icon:IconImage(IconBack) action:@selector(back:) tip:L(@"Back 10 s (left arrow)") x:50 width:64 in:ctl];
    NSButton *fwd = [self button:@"10" icon:IconImage(IconForward) action:@selector(forward:) tip:L(@"Forward 10 s (right arrow)") x:110 width:64 in:ctl];
    fwd.imagePosition = NSImageRight;
    NSImageView *speaker = [[NSImageView alloc] initWithFrame:NSMakeRect(180, 13, 16, 16)];
    speaker.image = IconImage(IconVolume);
    [ctl addSubview:speaker];
    _volume = [[NSSlider alloc] initWithFrame:NSMakeRect(200, 11, 76, 20)];
    _volume.maxValue = 1; _volume.doubleValue = 1; _volume.toolTip = L(@"Volume"); _volume.refusesFirstResponder = YES;
    _volume.target = self; _volume.action = @selector(volumeChanged:);
    [ctl addSubview:_volume];
    _quality = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(282, 7, 80, 26) pullsDown:NO];
    for (NSNumber *q in @[@240, @360, @480, @720]) {
        [_quality addItemWithTitle:[NSString stringWithFormat:@"%@p", q]];
        _quality.lastItem.tag = q.integerValue;
    }
    [_quality selectItemWithTag:[NSUserDefaults.standardUserDefaults integerForKey:@"quality"]];
    _quality.target = self; _quality.action = @selector(qualityChanged:); _quality.refusesFirstResponder = YES;
    [ctl addSubview:_quality];
    [self button:@"URL" icon:IconImage(IconLink) action:@selector(copyStart:) tip:L(@"Copy the URL from the start (⌘C)") x:366 width:76 in:ctl];
    [self button:L(@"URL here") icon:IconImage(IconClock) action:@selector(copyHere:) tip:L(@"Copy the URL at the current position (⇧⌘C)") x:438 width:104 in:ctl];
    _sideButton = [self button:@"" icon:[NSImage imageNamed:NSImageNameListViewTemplate] action:@selector(toggleSide:) tip:L(@"Show / hide the list (⌘L)") x:538 width:50 in:ctl];
    _sideButton.enabled = NO;
    _autoButton = [self button:@"Auto" icon:IconImage(IconNext) action:@selector(toggleAuto:) tip:L(@"Autoplay: when a video ends, play the next one in the list") x:584 width:80 in:ctl];
    _autoButton.enabled = NO;
    _ccButton = [self button:@"" icon:IconImage(IconCaptions) action:@selector(tracksMenu:) tip:L(@"Audio track and captions (C turns captions on and off)") x:660 width:50 in:ctl];
    [self button:@"" icon:[NSImage imageNamed:NSImageNameEnterFullScreenTemplate] action:@selector(fullScreen:) tip:L(@"Full screen (double-click the video)") x:706 width:50 in:ctl];
    _title = [self label:NSMakeRect(760, 18, W - 766, 19) in:ctl];
    _title.font = [NSFont systemFontOfSize:14 weight:NSFontWeightHeavy];
    _channel = [self label:NSMakeRect(760, 4, W - 766, 15) in:ctl];
    _status = [self style:[[StatusField alloc] initWithFrame:_channel.frame] in:ctl];
    for (NSTextField *t in @[_title, _channel, _status]) {
        t.autoresizingMask = NSViewWidthSizable;
        t.cell.usesSingleLineMode = YES;
        t.lineBreakMode = NSLineBreakByTruncatingTail;
        if (t == _title) continue;
        t.font = [NSFont systemFontOfSize:11];
        t.textColor = NSColor.secondaryLabelColor;
    }
    _status.onText = ^{ [weakSelf statusChanged]; };

    [_window center];
    [_window setFrameAutosaveName:@"main"];
    NSSize size = _window.contentView.bounds.size; // tamanho salvo por uma versão com menos botões
    if (size.width < W) [_window setContentSize:NSMakeSize(W, size.height)];
}

- (void)buildMenu {
    NSMenu *bar = [NSMenu new];
    NSMenu *(^sub)(NSString *) = ^(NSString *t) {
        NSMenuItem *i = [bar addItemWithTitle:t action:nil keyEquivalent:@""];
        i.submenu = [[NSMenu alloc] initWithTitle:t];
        return i.submenu;
    };
    NSMenu *m = sub(@"MiniTube");
    [m addItemWithTitle:L(@"Hide") action:@selector(hide:) keyEquivalent:@"h"];
    [m addItemWithTitle:L(@"Quit") action:@selector(terminate:) keyEquivalent:@"q"];
    // ⌘C/⌘V valem para o campo de texto quando ele tem o foco; senão chegam a copy:/paste: daqui.
    m = sub(L(@"Edit"));
    [m addItemWithTitle:L(@"Cut") action:@selector(cut:) keyEquivalent:@"x"];
    [m addItemWithTitle:L(@"Copy / copy URL from the start") action:@selector(copy:) keyEquivalent:@"c"];
    [m addItemWithTitle:L(@"Copy URL at the current position") action:@selector(copyHere:) keyEquivalent:@"C"];
    [m addItemWithTitle:L(@"Paste / open copied URL") action:@selector(paste:) keyEquivalent:@"v"];
    [m addItemWithTitle:L(@"Select all") action:@selector(selectAll:) keyEquivalent:@"a"];
    m = sub(L(@"Window"));
    NSMenuItem *fs = [m addItemWithTitle:L(@"Full screen") action:@selector(toggleFullScreen:) keyEquivalent:@"f"];
    fs.keyEquivalentModifierMask = NSCommandKeyMask | NSControlKeyMask;
    [m addItemWithTitle:L(@"Show / hide the list") action:@selector(toggleSide:) keyEquivalent:@"l"];
    [m addItemWithTitle:L(@"Minimize") action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    NSApp.mainMenu = bar;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"quality": @480, @"volume": @1, @"autoList": @YES, @"ccSize": @1, @"ccBack": @1}];
    _autoSearch = [NSUserDefaults.standardUserDefaults boolForKey:@"autoSearch"];
    _autoList = [NSUserDefaults.standardUserDefaults boolForKey:@"autoList"];
    NSDictionary *env = NSProcessInfo.processInfo.environment;
    BOOL test = env[@"MINITUBE_SELFTEST"] != nil;
    _board = test ? [NSPasteboard pasteboardWithUniqueName] : NSPasteboard.generalPasteboard;
    _player = [AVPlayer new];
    [self buildMenu];
    [self buildWindow];
    _volume.doubleValue = _player.volume = [NSUserDefaults.standardUserDefaults floatForKey:@"volume"];
    _video.playerLayer.player = _player;
    __weak App *me = self;
    _account = [[AccountUI alloc] initWithWindow:_window];
    _account.onStatus = ^(NSString *t) { [me setStatus:t]; };
    _account.onItems = ^(NSArray *items) { [me showAccountItems:items]; };
    _remote = [[RemoteUI alloc] initWithWindow:_window];
    _remote.onStatus = ^(NSString *t) { [me setStatus:t]; };
    _remote.onChange = ^(BOOL on) { [me remoteChanged:on]; };
    _remote.server.onState = ^{ return [me remoteState]; };
    _remote.server.onList = ^{ return [me remoteList]; };
    _remote.server.onTracks = ^{ return [me remoteTracks]; };
    _remote.server.onCommand = ^(NSString *c, id v) { [me remoteCommand:c value:v]; };
    if (!test) [_remote resume]; // a cópia de teste não é assinada, e o firewall voltaria a perguntar
    if (test && env[@"MINITUBE_QUALITY"]) [_quality selectItemWithTag:[env[@"MINITUBE_QUALITY"] integerValue]];

    __weak App *weakSelf = self;
    [_player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2) queue:dispatch_get_main_queue()
                                     usingBlock:^(CMTime t) { [weakSelf refresh]; }];
    [_player addObserver:self forKeyPath:@"rate" options:0 context:NULL];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSKeyDownMask handler:^NSEvent *(NSEvent *e) { return [weakSelf key:e]; }];

#ifdef TESTING
    if (env[@"MINITUBE_BEHIND"]) [_window orderBack:nil]; else // não atrapalha quem está usando o computador
#endif
    { [_window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; }
    for (NSUInteger i = 1; i < NSProcessInfo.processInfo.arguments.count; i++) {
        NSString *a = NSProcessInfo.processInfo.arguments[i];
        if ([a hasPrefix:@"-"]) i++; // preferência do sistema, ex.: -AppleLanguages "(es)"
        else { _field.stringValue = a; [self openField:nil]; break; }
    }
#ifdef TESTING
    if (env[@"MINITUBE_REMOTETEST"]) { // liga o controle, informa o link e encerra sozinho
        [_remote show:nil]; _player.muted = YES;
        Later(1, ^{ printf("link %s\nfolha janela=%ld principal=%ld\n", self->_remote.link.UTF8String, (long)[[self->_remote valueForKey:@"sheet"] windowNumber], (long)self->_window.windowNumber); fflush(stdout); });
        Later([env[@"MINITUBE_REMOTETEST"] doubleValue], ^{ exit(0); });
        return;
    }
    if (env[@"MINITUBE_ACCOUNTTEST"]) { [self accountTest]; return; }
#endif
    if (test && env[@"MINITUBE_SIDETEST"]) [self sideTest];
    else if (test) [self selfTest:MAX(10, [env[@"MINITUBE_SELFTEST"] doubleValue])];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return YES; }

- (NSEvent *)key:(NSEvent *)e {
    if (e.window != _window || [_window.firstResponder isKindOfClass:NSText.class]) return e;
    if (e.modifierFlags & (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask)) return e;
    switch (e.keyCode) {
        case 49: if (!e.isARepeat) [self togglePlay:nil]; return nil;
        case 8: if (!e.isARepeat) [self toggleCaptions]; return nil; // C
        case 123: [self back:nil]; return nil;
        case 124: [self forward:nil]; return nil;
    }
    return e;
}

#pragma mark Abrir

- (void)openField:(id)s {
    _remoteSearch = NO;
    NSString *text = [_field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) return;
    if ([YTLink linkFromText:text] || [text rangeOfString:@"://"].length) [self openText:text];
    else [self search:text];
}
- (void)paste:(id)s { [self openText:[_board stringForType:NSPasteboardTypeString]]; }

- (void)openText:(NSString *)text {
    YTLink *l = [YTLink linkFromText:text ?: @""];
    if (!l) { _status.stringValue = L(@"Not a YouTube URL"); return; }
    _field.stringValue = text.length < 500 ? text : [YTLink URLStringForID:l.videoID at:l.start];
    [_window makeFirstResponder:_video];
    if (l.listID) [self openList:l];
    else { _listRequest++; _side.current = -1; } // a lista anterior continua disponível na coluna
    if (l.videoID) [self open:l.videoID at:l.start];
}

- (void)open:(NSString *)videoID at:(double)start {
    _retried = _advanced = NO;
    [self load:videoID at:start play:YES];
}

- (void)openList:(YTLink *)l {
    NSUInteger req = ++_listRequest;
    if (!l.videoID) _status.stringValue = L(@"Loading list…");
    [YTList playlist:l.listID around:l.videoID completion:^(NSArray *items, NSString *error) {
        if (req != self->_listRequest) return;
        // Com vídeo na URL, falhar a lista não impede a reprodução.
        if (!items) { self->_status.stringValue = self->_status.toolTip = error; return; }
        [self showItems:items playlist:YES];
        if (!l.videoID) { [self playItem:0]; return; }
        self->_side.current = (NSInteger)[items indexOfObjectPassingTest:^BOOL(YTItem *i, NSUInteger n, BOOL *stop) {
            return [i.videoID isEqualToString:self->_videoID];
        }];
    }];
}

// Não interrompe o vídeo em reprodução: os resultados só ocupam a coluna.
- (void)search:(NSString *)query {
    NSUInteger req = ++_listRequest;
    _status.stringValue = L(@"Searching…");
    [_window makeFirstResponder:_video];
    [YTList search:query completion:^(NSArray *items, NSString *error) {
        if (req != self->_listRequest) return;
        self->_status.stringValue = error ?: @"";
        if (items) [self showItems:items playlist:NO];
    }];
}

- (void)playItem:(NSInteger)i {
    if (i < 0 || i >= (NSInteger)_side.items.count) return;
    _side.current = i;
    [self open:_side.items[i].videoID at:0];
}

- (void)accountMenu:(NSView *)button { [_account showMenuFrom:button]; }
- (void)showTitle:(NSString *)title channel:(NSString *)channel {
    _title.stringValue = _title.toolTip = title ?: @"";
    _channel.stringValue = _channel.toolTip = channel ?: @"";
}
// Com o vídeo pronto a mensagem é passageira; sem ele (carregando, erro) fica até a próxima.
- (void)statusChanged {
    _channel.hidden = _status.stringValue.length > 0;
    NSUInteger n = ++_statusChange;
    if (_channel.hidden) Later(6, ^{
        if (n == self->_statusChange && self->_ready) self->_status.stringValue = self->_status.toolTip = @"";
    });
}
- (void)setStatus:(NSString *)t { _status.stringValue = _status.toolTip = t; }
- (void)showAccountItems:(NSArray *)items {
    _listRequest++;
    [self showItems:items playlist:YES];
    if (_fullScreen) { _sideFull = YES; [self layoutSide]; }
}

#pragma mark Controle remoto

- (void)remoteControl:(id)s { [_remote show:s]; [self remoteChanged:_remote.server.running]; }
- (void)remoteChanged:(BOOL)on { [self mark:_remoteButton icon:IconImage(IconPhone) on:on]; }

- (NSDictionary *)remoteState {
    return @{@"title": _videoID ? _window.title : @"", @"pos": @([self position]), @"dur": @([self duration]), @"playing": @([self playing]),
             @"volume": @(_player.volume), @"full": @(_fullScreen), @"auto": @([self autoplay]), @"side": @(!_side.hidden), @"status": _status.stringValue,
             @"count": @(_side.items.count), @"current": @(_side.current), @"version": @(_listVersion),
             @"tracks": @(_tracksVersion), @"audio": _audioID ?: @"", @"cc": _captionID ?: @"", @"style": [self captionStyle]};
}
- (NSArray *)remoteList {
    NSMutableArray *a = [NSMutableArray array];
    for (YTItem *i in _side.items) [a addObject:@{@"id": i.videoID, @"title": i.title, @"channel": i.channel, @"length": i.length}];
    return a;
}
- (NSDictionary *)remoteTracks {
    NSArray *(^list)(NSArray *) = ^(NSArray *tracks) {
        NSMutableArray *a = [NSMutableArray array];
        for (YTTrack *t in tracks) [a addObject:@{@"id": t.ID, @"name": t.name}];
        return a;
    };
    return @{@"audio": list(_stream.audio), @"cc": list(_stream.captions)};
}
- (void)remoteCommand:(NSString *)c value:(id)v {
    double n = [v isKindOfClass:NSNumber.class] ? [v doubleValue] : 0;
    if (!isfinite(n)) n = 0;
    if ([c isEqualToString:@"toggle"]) { if (_item || _videoID) [self togglePlay:nil]; }
    else if ([c isEqualToString:@"skip"]) { if (_item) [self seekTo:[self position] + n]; }
    else if ([c isEqualToString:@"seek"]) { if (_item) [self seekTo:n]; }
    else if ([c isEqualToString:@"volume"]) { _volume.doubleValue = MIN(1, MAX(0, n)); [self volumeChanged:nil]; }
    else if ([c isEqualToString:@"play"]) { if ([v isKindOfClass:NSNumber.class]) [self playItem:[v integerValue]]; }
    else if ([c isEqualToString:@"next"]) [self playItem:_side.current + 1];
    else if ([c isEqualToString:@"prev"]) [self playItem:_side.current - 1];
    else if ([c isEqualToString:@"auto"]) { if (_side.items.count) [self toggleAuto:nil]; }
    else if ([c isEqualToString:@"audio"]) { if ([v isKindOfClass:NSString.class]) [self selectAudio:[YTTrack in:_stream.audio ID:v]]; }
    else if ([c isEqualToString:@"cc"]) { if ([v isKindOfClass:NSString.class] && _stream) [self selectCaption:[YTTrack in:_stream.captions ID:v]]; }
    else if ([c isEqualToString:@"ccstyle"]) {
        if ([v isKindOfClass:NSDictionary.class]) for (id k in v) if ([v[k] isKindOfClass:NSNumber.class]) [self setCaptionStyle:k to:[v[k] integerValue]];
    }
    else if ([c isEqualToString:@"side"]) [self toggleSide:nil];
    else if ([c isEqualToString:@"full"]) {
        [NSApp activateIgnoringOtherApps:YES];
        if (_window.miniaturized) [_window deminiaturize:nil];
        [_window toggleFullScreen:nil];
    }
    else if ([c isEqualToString:@"open"] && [v isKindOfClass:NSString.class] && [v length] < 2000) {
        _field.stringValue = [[v componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
        [self openField:nil];
        _remoteSearch = YES;
    }
}

#pragma mark Coluna de miniaturas

- (void)showItems:(NSArray *)items playlist:(BOOL)playlist {
    _side.items = items;
    _isPlaylist = playlist;
    _sideWindow = YES;
    if (!playlist && !_remoteSearch) _sideFull = YES; // quem pesquisa em tela cheia quer ver o resultado
    _listVersion++;
    [self layoutSide];
}
- (void)toggleSide:(id)s {
    if (_side.items.count) { if (_fullScreen) _sideFull = !_sideFull; else _sideWindow = !_sideWindow; }
    [self layoutSide];
}
- (void)fullScreen:(id)s { [_window toggleFullScreen:nil]; }

- (BOOL)autoplay { return _isPlaylist ? _autoList : _autoSearch; }
- (void)toggleAuto:(id)s {
    BOOL on = ![self autoplay];
    if (_isPlaylist) _autoList = on; else _autoSearch = on;
    [NSUserDefaults.standardUserDefaults setBool:on forKey:_isPlaylist ? @"autoList" : @"autoSearch"];
    _status.stringValue = on ? L(@"Autoplay on") : L(@"Autoplay off");
    [self layoutSide];
}

- (void)layoutSide {
    BOOL any = _side.items.count > 0, show = any && (_fullScreen ? _sideFull : _sideWindow);
    _side.hidden = !show;
    _sideButton.enabled = _autoButton.enabled = any;
    [self mark:_sideButton icon:[NSImage imageNamed:NSImageNameListViewTemplate] on:show];
    [self mark:_autoButton icon:IconImage(IconNext) on:any && [self autoplay]];
    NSSize all = _window.contentView.bounds.size;
    CGFloat side = _side.frame.size.width, y = _fullScreen ? 0 : kBottom, h = all.height - (_fullScreen ? 0 : kTop + kBottom);
    _video.frame = NSMakeRect(0, y, show ? all.width - side : all.width, h);
    _side.frame = NSMakeRect(all.width - side, y, side, h);
}

// Em tela cheia o vídeo ocupa tudo, e cada barra só aparece com o mouse sobre o lugar dela.
- (void)setFull:(BOOL)full {
    _fullScreen = full;
    if (full) _sideFull = NO;
    [_barTimer invalidate]; _barTimer = nil;
    _barSeen = _ctlSeen = 0;
    _bar.hidden = _ctl.hidden = NO;
    [self layoutSide];
    if (!full) return;
    [_window makeFirstResponder:_video]; // senão o campo de busca com o foco prenderia a barra de cima
    // No modo padrão do run loop o timer para durante arrastos e menus abertos: a barra em uso não some.
    _barTimer = [NSTimer timerWithTimeInterval:0.15 target:self selector:@selector(updateBars) userInfo:nil repeats:YES];
    _barTimer.tolerance = 0.05;
    [NSRunLoop.mainRunLoop addTimer:_barTimer forMode:NSDefaultRunLoopMode];
}
- (void)updateBars {
    if (_window.attachedSheet) return;
    NSRect all = _window.contentView.bounds;
    NSPoint p = _mouse ? _mouse() : [_window convertRectFromScreen:(NSRect){NSEvent.mouseLocation, NSZeroSize}].origin;
    BOOL in = NSMouseInRect(p, NSInsetRect(all, -1, -1), NO), idle = !_videoID; // sem vídeo não há o que descobrir
    // Sobre a coluna, o mouse está escolhendo um item: só mantém a barra que já estiver visível.
    BOOL list = !_side.hidden && p.x >= NSMinX(_side.frame);
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    // Folga maior em cima: na borda, o menu do OS X cobre a barra até o mouse descer um pouco.
    BOOL top = in && p.y >= all.size.height - (_bar.hidden ? kTop : kTop + 30) && !(list && _bar.hidden);
    BOOL bottom = in && p.y <= (_ctl.hidden ? kBottom : kBottom + 10) && !(list && _ctl.hidden);
    if (top || idle || [_window.firstResponder isKindOfClass:NSText.class]) _barSeen = now;
    if (bottom || idle) _ctlSeen = now;
    BOOL hideTop = now - _barSeen > 0.8, hideBottom = now - _ctlSeen > 0.8;
    if (_bar.hidden != hideTop) _bar.hidden = hideTop;
    if (_ctl.hidden != hideBottom) _ctl.hidden = hideBottom;
    if (_cues) [self layoutCaption]; // sai de baixo da barra que aparecer
}
- (void)windowWillEnterFullScreen:(NSNotification *)n { [self setFull:YES]; }
- (void)windowDidFailToEnterFullScreen:(NSWindow *)w { [self setFull:NO]; }
- (void)windowDidExitFullScreen:(NSNotification *)n { [self setFull:NO]; }

- (BOOL)advance {
    NSInteger next = _side.current + 1;
    if (![self autoplay] || _side.current < 0 || next >= (NSInteger)_side.items.count) return NO;
    [self playItem:next];
    _advanced = YES;
    return YES;
}
- (void)ended:(NSNotification *)n { if (n.object == _item) [self advance]; }

// Vídeo indisponível: no auto-play pula para o próximo; aberto pelo usuário, mostra o motivo.
- (void)giveUp:(NSString *)why {
    _loading = NO;
    [self rateChanged];
    if (_advanced && [self advance]) return;
    _status.stringValue = _status.toolTip = why;
}

#pragma mark Reprodução

- (void)load:(NSString *)videoID at:(double)start play:(BOOL)play {
    NSUInteger req = ++_request;
    [self setItem:nil];
    [self loadCaption:nil];
    _audioID = nil; _tracksVersion++;
    YTItem *known = nil; // a coluna já sabe o título; senão ele chega com o vídeo
    for (YTItem *i in _side.items) if ([i.videoID isEqualToString:videoID]) { known = i; break; }
    [self showTitle:known.title channel:known.channel];
    _videoID = videoID; _stream = nil; _wantsPlay = play; _loading = YES;
    [self rateChanged];
    _status.stringValue = L(@"Loading…");
    [YTStream resolve:videoID completion:^(YTStream *stream, NSString *error) {
        if (req != self->_request) return;
        if (!stream) { [self giveUp:error]; return; }
        self->_stream = stream;
        self->_window.title = stream.title;
        [self showTitle:stream.title channel:stream.channel];
        NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
        self->_audioID = ([YTTrack in:stream.audio language:[u stringForKey:@"audioLang"]] ?: stream.audio.firstObject).ID;
        self->_tracksVersion++;
        if ([u boolForKey:@"cc"]) [self loadCaption:[YTTrack in:stream.captions language:[u stringForKey:@"ccLang"]]];
        [self startAt:start];
    }];
}

- (void)startAt:(double)start {
    NSString *playlist = [YTStream playlistFromMaster:_stream.master maxHeight:_quality.selectedTag audio:_audioID];
    if (!playlist) { [self giveUp:L(@"No H.264 version of this video")]; return; }
    _playlist = playlist;
    _pendingStart = start;
    _loading = YES;
    // Esquema próprio: o AVPlayer pede a lista mestre a este objeto e busca o resto direto do YouTube.
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"minitube://%@/master.m3u8", NSUUID.UUID.UUIDString]];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    [asset.resourceLoader setDelegate:self queue:dispatch_get_main_queue()];
    [self setItem:[AVPlayerItem playerItemWithAsset:asset]];
}

- (BOOL)resourceLoader:(AVAssetResourceLoader *)rl shouldWaitForLoadingOfRequestedResource:(AVAssetResourceLoadingRequest *)r {
    NSData *d = [_playlist dataUsingEncoding:NSUTF8StringEncoding];
    r.contentInformationRequest.contentType = @"public.m3u-playlist";
    r.contentInformationRequest.contentLength = d.length;
    [r.dataRequest respondWithData:d];
    [r finishLoading];
    return YES;
}

- (void)setItem:(AVPlayerItem *)item {
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    if (_item) {
        [_item removeObserver:self forKeyPath:@"status"];
        [nc removeObserver:self name:AVPlayerItemFailedToPlayToEndTimeNotification object:_item];
        [nc removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:_item];
    }
    // No 10.11, se a última referência ao item cair na thread de notificações do AVFoundation, o dealloc trava
    // ali e leva junto o próximo uso do player. Segurado até as notificações acabarem, ele é solto na principal.
    __block AVPlayerItem *old = _item;
    if (old) Later(10, ^{ old = nil; });
    _item = item;
    _ready = NO;
    if (item) {
        [item addObserver:self forKeyPath:@"status" options:0 context:NULL];
        [nc addObserver:self selector:@selector(failed:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:item];
        [nc addObserver:self selector:@selector(ended:) name:AVPlayerItemDidPlayToEndTimeNotification object:item];
    }
    [_player pause]; // senão o item novo herda a velocidade do anterior e toca sem passar por ready
    [_player replaceCurrentItemWithPlayerItem:item];
    [self refresh];
}

- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (o == self->_player) { [self rateChanged]; return; }
        if (o != self->_item) return;
        if (self->_item.status == AVPlayerItemStatusFailed) [self failed:nil];
        else if (self->_item.status == AVPlayerItemStatusReadyToPlay) [self ready];
    });
}

- (void)ready {
    if (_ready) return; // o status pode ser notificado mais de uma vez
    _ready = YES;
    _loading = NO;
    _status.stringValue = @"";
    double start = _pendingStart;
    _pendingStart = 0;
    if (start > 0) [self seekTo:start];
    if (_wantsPlay) [_player play];
    [self rateChanged];
    [self refresh];
}

- (void)failed:(NSNotification *)n {
    if (n && n.object != _item) return;
    NSString *why = _item.error.localizedDescription ?: L(@"Playback failed");
    NSLog(@"falha: %@", _item.error);
    if (_retried || !_videoID) { [self giveUp:why]; return; }
    // Endereços do YouTube expiram em algumas horas: pede outro e retoma de onde estava.
    _retried = YES;
    [self load:_videoID at:[self position] play:_wantsPlay];
}

#pragma mark Áudio e legendas

static NSString *StyleKey(NSString *k) { return @{@"size": @"ccSize", @"color": @"ccColor", @"back": @"ccBack", @"top": @"ccTop"}[k]; }
static NSInteger StyleCount(NSString *k) { return [@{@"size": @4, @"color": @4, @"back": @3, @"top": @2}[k] integerValue]; }

- (NSDictionary *)captionStyle {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"size", @"color", @"back", @"top"])
        d[k] = @(MAX(0, MIN(StyleCount(k) - 1, [NSUserDefaults.standardUserDefaults integerForKey:StyleKey(k)])));
    return d;
}
- (void)setCaptionStyle:(NSString *)key to:(NSInteger)value {
    if (!StyleKey(key) || value < 0 || value >= StyleCount(key)) return;
    [NSUserDefaults.standardUserDefaults setInteger:value forKey:StyleKey(key)];
    _caption.style = [self captionStyle];
    [self layoutCaption];
}

// A preferência é pelo idioma, e vale para os próximos vídeos; a faixa original fica como "nenhuma".
- (void)selectAudio:(YTTrack *)t {
    if (!t || [t.ID isEqualToString:_audioID]) return;
    [NSUserDefaults.standardUserDefaults setObject:t.original ? @"" : t.language forKey:@"audioLang"];
    _audioID = t.ID;
    _status.stringValue = L(@"Loading…");
    if (!_loading) _wantsPlay = [self playing];
    [self startAt:[self position]];
}
- (void)selectCaption:(YTTrack *)t {
    [NSUserDefaults.standardUserDefaults setBool:t != nil forKey:@"cc"];
    if (t) [NSUserDefaults.standardUserDefaults setObject:t.language forKey:@"ccLang"];
    [self loadCaption:t];
}
- (void)toggleCaptions {
    if (!_stream) return;
    if (_captionID) { [self selectCaption:nil]; return; }
    NSArray *all = _stream.captions;
    if (!all.count) { _status.stringValue = L(@"This video has no captions"); return; }
    [self selectCaption:[YTTrack in:all language:[NSUserDefaults.standardUserDefaults stringForKey:@"ccLang"]] ?: [YTTrack in:all language:YTLanguage()] ?: all[0]];
}
- (void)loadCaption:(YTTrack *)t {
    [self setCues:nil];
    _captionID = t.ID;
    [self mark:_ccButton icon:IconImage(IconCaptions) on:t != nil];
    if (!t) return;
    NSUInteger req = _request;
    [YTStream loadCaption:t completion:^(NSData *d, NSString *error) {
        if (req != self->_request || ![t.ID isEqualToString:self->_captionID]) return;
        YTCaptions *c = error ? nil : [YTCaptions captionsFromJSON:d];
        if (c) { [self setCues:c]; return; }
        self->_captionID = nil;
        [self mark:self->_ccButton icon:IconImage(IconCaptions) on:NO];
        self->_status.stringValue = self->_status.toolTip = error ?: L(@"Captions unavailable");
    }];
}
- (void)setCues:(YTCaptions *)c {
    _cues = c;
    if (_captionTimer) { [_player removeTimeObserver:_captionTimer]; _captionTimer = nil; }
    __weak App *me = self;
    if (c) _captionTimer = [_player addPeriodicTimeObserverForInterval:CMTimeMake(1, 10) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) { [me updateCaption]; }];
    [self updateCaption];
}
- (void)updateCaption {
    NSString *t = _loading ? nil : [_cues textAt:[self position]];
    if (t == _caption.text || [t isEqualToString:_caption.text]) return;
    _caption.text = t;
    [self layoutCaption];
}
- (void)layoutCaption {
    NSRect all = _video.bounds, r = NSIntersectionRect(all, _video.playerLayer.videoRect);
    if (r.size.height < 40) r = all;
    CGFloat low = _fullScreen && !_ctl.hidden ? MAX(0, kBottom - NSMinY(r)) : 0, high = _fullScreen && !_bar.hidden ? MAX(0, kTop - (NSMaxY(all) - NSMaxY(r))) : 0;
    [_caption layoutInRect:r insetBottom:low top:high];
}

- (void)tracksMenu:(NSButton *)b {
    NSMenu *m = [NSMenu new];
    NSMenu *(^sub)(NSString *) = ^(NSString *title) {
        NSMenuItem *i = [m addItemWithTitle:title action:nil keyEquivalent:@""];
        i.submenu = [NSMenu new];
        i.submenu.autoenablesItems = NO;
        return i.submenu;
    };
    NSMenuItem *(^add)(NSMenu *, NSString *, SEL, id, BOOL) = ^(NSMenu *to, NSString *title, SEL a, id value, BOOL on) {
        NSMenuItem *i = [to addItemWithTitle:title action:a keyEquivalent:@""];
        i.target = self; i.representedObject = value; i.state = on ? NSOnState : NSOffState;
        return i;
    };
    NSMenu *s = sub(L(@"Audio track"));
    for (YTTrack *t in _stream.audio) add(s, t.name, @selector(pickAudio:), t, [t.ID isEqualToString:_audioID]);
    if (!s.numberOfItems) add(s, L(@"This video has a single track"), nil, nil, NO).enabled = NO;
    s = sub(L(@"Captions"));
    if (_stream.captions.count) add(s, L(@"Off"), @selector(pickCaption:), nil, !_captionID);
    for (YTTrack *t in _stream.captions) add(s, t.name, @selector(pickCaption:), t, [t.ID isEqualToString:_captionID]);
    if (!s.numberOfItems) add(s, L(@"This video has no captions"), nil, nil, NO).enabled = NO;
    [m addItem:NSMenuItem.separatorItem];
    NSDictionary *now = [self captionStyle];
    for (NSArray *o in @[@[@"size", L(@"Caption size"), L(@"Small"), L(@"Medium"), L(@"Large"), L(@"Very large")],
                         @[@"color", L(@"Caption color"), L(@"White"), L(@"Yellow"), L(@"Green"), L(@"Cyan")],
                         @[@"back", L(@"Caption background"), L(@"None, with outline"), L(@"Translucent"), L(@"Solid")],
                         @[@"top", L(@"Caption position"), L(@"Bottom"), L(@"Top")]]) {
        s = sub(o[1]);
        for (NSUInteger i = 2; i < o.count; i++) add(s, o[i], @selector(pickStyle:), @[o[0], @(i - 2)], [now[o[0]] unsignedIntegerValue] == i - 2);
    }
    [m popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(b.bounds) + 4) inView:b];
}
- (void)pickAudio:(NSMenuItem *)i { [self selectAudio:i.representedObject]; }
- (void)pickCaption:(NSMenuItem *)i { [self selectCaption:i.representedObject]; }
- (void)pickStyle:(NSMenuItem *)i { [self setCaptionStyle:i.representedObject[0] to:[i.representedObject[1] integerValue]]; }

#pragma mark Controles

- (double)position {
    if (_pendingStart > 0) return _pendingStart;
    double p = CMTimeGetSeconds(_player.currentTime);
    return isfinite(p) && p > 0 ? p : 0;
}
- (double)duration {
    double d = _item ? CMTimeGetSeconds(_item.duration) : 0;
    return isfinite(d) ? d : 0;
}

- (void)seekTo:(double)t {
    double d = [self duration];
    t = MAX(0, d > 0 ? MIN(t, d - 1) : t);
    [_player seekToTime:CMTimeMakeWithSeconds(t, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

- (BOOL)playing { return _loading ? _wantsPlay : _player.rate != 0; }
- (void)togglePlay:(id)s {
    if (_loading) { _wantsPlay = !_wantsPlay; [self rateChanged]; return; }
    if (!_item) { if (_videoID) [self load:_videoID at:0 play:YES]; else [self openField:nil]; return; }
    _wantsPlay = _player.rate == 0;
    if (!_wantsPlay) { [_player pause]; return; }
    double d = [self duration];
    if (d > 0 && [self position] >= d - 0.5) [self seekTo:0];
    [_player play];
}
- (void)back:(id)s { if (_item) [self seekTo:[self position] - 10]; }
- (void)forward:(id)s { if (_item) [self seekTo:[self position] + 10]; }
- (void)volumeChanged:(id)s {
    _player.volume = _volume.floatValue;
    [NSUserDefaults.standardUserDefaults setFloat:_volume.floatValue forKey:@"volume"];
}
- (void)qualityChanged:(id)s {
    [NSUserDefaults.standardUserDefaults setInteger:_quality.selectedTag forKey:@"quality"];
    if (_stream) { _status.stringValue = L(@"Loading…"); [self startAt:[self position]]; }
}
- (void)seekSlider:(id)s {
    // Arrastar só mostra o tempo; o salto acontece ao soltar, para não sobrecarregar a máquina.
    _dragging = NSApp.currentEvent.type != NSLeftMouseUp;
    if (_dragging) _time.stringValue = [NSString stringWithFormat:@"%@ / %@", Clock(_seek.doubleValue), Clock([self duration])];
    else [self seekTo:_seek.doubleValue];
}

- (void)copyURLAt:(double)t {
    if (!_videoID) return;
    [_board clearContents];
    [_board setString:[YTLink URLStringForID:_videoID at:(NSInteger)t] forType:NSPasteboardTypeString];
    _status.stringValue = t >= 1 ? [NSString stringWithFormat:L(@"URL copied at %@"), Clock(t)] : L(@"URL copied");
}
- (void)copy:(id)s { [self copyURLAt:0]; }
- (void)copyStart:(id)s { [self copyURLAt:0]; }
- (void)copyHere:(id)s { [self copyURLAt:[self position]]; }

- (void)refresh {
    double d = [self duration];
    _seek.enabled = d > 0;
    if (_dragging) return;
    _seek.maxValue = d > 0 ? d : 1;
    _seek.doubleValue = d > 0 ? [self position] : 0;
    _time.stringValue = _item ? [NSString stringWithFormat:@"%@ / %@", Clock([self position]), d > 0 ? Clock(d) : @"--"] : @"";
}

- (void)rateChanged {
    BOOL playing = [self playing];
    _play.image = IconImage(playing ? IconPause : IconPlay);
    if (playing && !_awake)
        _awake = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiated | NSActivityIdleDisplaySleepDisabled reason:L(@"Playing video")];
    else if (!playing && _awake) { [NSProcessInfo.processInfo endActivity:_awake]; _awake = nil; }
}

#pragma mark Autoteste (MINITUBE_SELFTEST=segundos)

static void Later(double s, dispatch_block_t b) { dispatch_after(dispatch_time(0, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), b); }
static double CPU(void) {
    struct rusage r; getrusage(RUSAGE_SELF, &r);
    return r.ru_utime.tv_sec + r.ru_stime.tv_sec + (r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6;
}
- (void)report:(NSString *)tag {
    BOOL audio = NO;
    for (AVPlayerItemTrack *t in _item.tracks) audio |= t.enabled && [t.assetTrack.mediaType isEqualToString:AVMediaTypeAudio];
    long dropped = 0, stalls = 0;
    for (AVPlayerItemAccessLogEvent *e in _item.accessLog.events) { dropped += MAX(0, e.numberOfDroppedVideoFrames); stalls += MAX(0, e.numberOfStalls); }
    printf("%-9s pos=%.1f/%.0f rate=%.0f %.0fx%.0f audio=%d vol=%.2f dropped=%ld stalls=%ld cpu=%.2f status='%s'\n", tag.UTF8String,
           [self position], [self duration], _player.rate, _item.presentationSize.width, _item.presentationSize.height, audio,
           _player.volume, dropped, stalls, CPU(), _status.stringValue.UTF8String);
    fflush(stdout);
}
- (void)reportSide:(NSString *)tag {
    printf("%-9s janela=%ld itens=%lu atual=%ld lista=%d coluna=%s video=%.0f/%.0f miniaturas=%lu titulo='%s'\n", tag.UTF8String, (long)_window.windowNumber, (unsigned long)_side.items.count,
           (long)_side.current, _isPlaylist, _side.hidden ? "oculta" : "visivel", _video.frame.size.width, _window.contentView.bounds.size.width,
           (unsigned long)_side.thumbnailsShown, _window.title.UTF8String);
    fflush(stdout);
}
- (void)reportBars:(NSString *)tag top:(BOOL)top bottom:(BOOL)bottom {
    BOOL ok = _bar.hidden == !top && _ctl.hidden == !bottom;
    printf("barras   %s %s: janela=%ld cima=%d baixo=%d video=%.0f/%.0f\n", ok ? "ok" : "FALHOU", tag.UTF8String, (long)_window.windowNumber,
           !_bar.hidden, !_ctl.hidden, _video.frame.size.height, _window.contentView.bounds.size.height);
    fflush(stdout);
}
// MINITUBE_SIDETEST=1: miniaturas, tela cheia e avanço automático no fim do vídeo.
- (void)sideTest {
    if (!_videoID && _side.items.count) [self playItem:0]; // pesquisa: abre o primeiro resultado
    _player.muted = YES;
    if (!_side.items.count) { Later(0.2, ^{ [self sideTest]; }); return; }
    [self waitReady:CFAbsoluteTimeGetCurrent() then:^{
        Later(4, ^{
            [self reportSide:@"janela"];
            Later(3, ^{ [self->_window toggleFullScreen:nil]; });
            // Mouse simulado: no meio, em cima, embaixo e de novo no meio.
            __block CGFloat my = 500;
            self->_mouse = ^{ return NSMakePoint(300, my); };
            Later(5.5, ^{ [self reportBars:@"meio" top:NO bottom:NO]; my = self->_window.contentView.bounds.size.height - 10; });
            Later(6, ^{ [self reportBars:@"emcima" top:YES bottom:NO]; my = 20; });
            Later(6.5, ^{ [self reportBars:@"embaixo" top:YES bottom:YES]; });
            Later(8, ^{ [self reportBars:@"embaixo2" top:NO bottom:YES]; my = 500; });
            Later(9.6, ^{ [self reportBars:@"saiu" top:NO bottom:NO]; });
            Later(7, ^{ [self reportSide:@"cheia"]; [self toggleSide:nil]; [self reportSide:@"cheiab"]; });
            Later(10, ^{ [self toggleSide:nil]; [self reportSide:@"cheiac"]; [self search:@"cartola"]; });
            Later(14, ^{ [self reportSide:@"cheiad"]; [self->_window toggleFullScreen:nil]; });
            Later(18, ^{
                [self reportSide:@"voltou"]; [self reportBars:@"janelab" top:YES bottom:YES];
                [self toggleSide:nil]; [self reportSide:@"oculta"];
                [self toggleSide:nil]; [self reportSide:@"mostra"];
                [self playItem:3]; self->_autoSearch = YES; [self layoutSide]; // sem gravar a preferência
            });
            Later(24, ^{ [self reportSide:@"item"]; [self seekTo:[self duration] - 2]; });
            Later(33, ^{ [self reportSide:@"avancou"]; [self report:@"tocando"]; exit(0); });
        });
    }];
}
#ifdef TESTING
// MINITUBE_ACCOUNTTEST=1 (só na compilação de teste, com tests/mock_google.py).
- (void)accountTest {
    [_account signIn:nil];
    Later(2, ^{ printf("folha    janela=%ld\n", (long)self->_account.sheet.windowNumber); fflush(stdout); });
    Later(7, ^{
        printf("status   %s\nmenu    ", self->_status.stringValue.UTF8String);
        for (NSMenuItem *i in self->_account.menu.itemArray) printf(" [%s%s]", i.title.UTF8String, i.submenu ? [NSString stringWithFormat:@" >%ld", (long)i.submenu.numberOfItems].UTF8String : "");
        puts(""); [self->_account liked:nil];
    });
    Later(10, ^{ [self reportSide:@"curtidos"]; });
    Later(12, ^{ exit(0); });
}
#endif
- (void)waitReady:(CFAbsoluteTime)t0 then:(dispatch_block_t)b {
    if (_player.rate != 0 && _video.playerLayer.readyForDisplay) { printf("abriu em %.1fs janela=%ld\n", CFAbsoluteTimeGetCurrent() - t0, (long)_window.windowNumber); fflush(stdout); b(); return; }
    if (CFAbsoluteTimeGetCurrent() - t0 > 40) { [self report:@"TIMEOUT"]; exit(1); }
    Later(0.1, ^{ [self waitReady:t0 then:b]; });
}
- (void)selfTest:(double)secs {
    [self waitReady:CFAbsoluteTimeGetCurrent() then:^{
        [self report:@"inicio"];
        Later(secs, ^{
            [self report:@"tocou"];
            [self togglePlay:nil];
            Later(1, ^{
                [self report:@"pausado"];
                [self copyHere:nil]; printf("aqui:   %s\n", [self->_board stringForType:NSPasteboardTypeString].UTF8String);
                [self copyStart:nil]; printf("inicio: %s\n", [self->_board stringForType:NSPasteboardTypeString].UTF8String);
                [self forward:nil];
                [self togglePlay:nil];
                Later(4, ^{ [self report:@"+10s"]; [self->_board releaseGlobally]; exit(0); });
            });
        });
    }];
}
@end

int main(void) {
    @autoreleasepool {
        // A cada servidor novo o CFNetwork varre o chaveiro do usuário atrás de um certificado de cliente:
        // ~2,7 s de CPU por servidor no iMac. Só este processo passa a ver apenas o chaveiro do sistema;
        // nada é gravado, e a validação dos certificados dos servidores continua igual.
        SecKeychainSetPreferenceDomain(kSecPreferencesDomainSystem);
        static App *app;
        app = [App new];
        NSApplication *a = NSApplication.sharedApplication;
        a.activationPolicy = NSApplicationActivationPolicyRegular;
        a.delegate = app;
        [a run];
    }
    return 0;
}
