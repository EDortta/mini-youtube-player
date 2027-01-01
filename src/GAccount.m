#import "GAccount.h"
#import "L10n.h"
#import <Security/Security.h>

static NSString *const kScope = @"https://www.googleapis.com/auth/youtube.readonly";
static const char kService[] = "MiniTube Google", kAccount[] = "refresh_token";

static id Str(id o, NSString *k) { id v = [o isKindOfClass:NSDictionary.class] ? o[k] : nil; return [v isKindOfClass:NSString.class] ? v : nil; }
static id Dic(id o, NSString *k) { id v = [o isKindOfClass:NSDictionary.class] ? o[k] : nil; return [v isKindOfClass:NSDictionary.class] ? v : nil; }

static NSString *Form(NSDictionary *d) {
    NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *k in d) [a addObject:[NSString stringWithFormat:@"%@=%@", k, [[d[k] description] stringByAddingPercentEncodingWithAllowedCharacters:ok]]];
    return [a componentsJoinedByString:@"&"];
}

#pragma mark Chaveiro

// main() limita este processo ao chaveiro do sistema (desempenho), por isso o de login é aberto pelo caminho.
static SecKeychainRef OpenKeychain(void) {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Keychains/login.keychain"];
#ifdef TESTING
    if (getenv("MINITUBE_KEYCHAIN")) path = @(getenv("MINITUBE_KEYCHAIN"));
#endif
    SecKeychainRef k = NULL;
    SecKeychainOpen(path.fileSystemRepresentation, &k);
    return k;
}
static OSStatus Find(SecKeychainRef k, NSString **secret, SecKeychainItemRef *item) {
    UInt32 n = 0; void *p = NULL;
    OSStatus r = SecKeychainFindGenericPassword(k, sizeof kService - 1, kService, sizeof kAccount - 1, kAccount, secret ? &n : NULL, secret ? &p : NULL, item);
    if (r == 0 && secret) { *secret = [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding]; SecKeychainItemFreeContent(NULL, p); }
    return r;
}
static NSString *LoadToken(void) {
    SecKeychainRef k = OpenKeychain(); NSString *s = nil;
    if (!k) return nil;
    Find(k, &s, NULL); CFRelease(k);
    return s;
}
static void DeleteToken(void) {
    SecKeychainRef k = OpenKeychain(); SecKeychainItemRef i = NULL;
    if (!k) return;
    if (Find(k, NULL, &i) == 0 && i) { SecKeychainItemDelete(i); CFRelease(i); }
    CFRelease(k);
}
static BOOL SaveToken(NSString *t) {
    DeleteToken();
    SecKeychainRef k = OpenKeychain();
    if (!k) return NO;
    NSData *d = [t dataUsingEncoding:NSUTF8StringEncoding];
    OSStatus r = SecKeychainAddGenericPassword(k, sizeof kService - 1, kService, sizeof kAccount - 1, kAccount, (UInt32)d.length, d.bytes, NULL);
    CFRelease(k);
    return r == 0;
}

@interface GEntry ()
@property (nonatomic, copy, readwrite) NSString *playlistID, *title;
@end
@implementation GEntry
@end

@implementation GAccount {
    NSString *_clientID, *_clientSecret, *_access, *_auth, *_api;
    NSDate *_expires;
    NSUInteger _login; // invalida a espera de um login cancelado
}

- (instancetype)init {
    if ((self = [super init])) {
        _auth = @"https://oauth2.googleapis.com/";
        _api = @"https://www.googleapis.com/youtube/v3/";
#ifdef TESTING
        if (getenv("MINITUBE_GOOGLE_BASE")) _auth = _api = @(getenv("MINITUBE_GOOGLE_BASE"));
#endif
        [self readClient:[NSData dataWithContentsOfURL:self.clientFile]];
    }
    return self;
}

#pragma mark Cliente OAuth

- (NSURL *)clientFile {
#ifdef TESTING
    if (getenv("MINITUBE_CLIENT")) return [NSURL fileURLWithPath:@(getenv("MINITUBE_CLIENT"))];
#endif
    NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [dir URLByAppendingPathComponent:@"MiniTube/client.json"];
}
- (BOOL)readClient:(NSData *)d {
    id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
    id c = Dic(j, @"installed");
    NSString *i = Str(c, @"client_id"), *s = Str(c, @"client_secret");
    if (!i.length || !s.length) return NO;
    _clientID = i; _clientSecret = s;
    return YES;
}
- (BOOL)configured { return _clientID != nil; }
- (BOOL)signedIn { return [NSUserDefaults.standardUserDefaults boolForKey:@"signedIn"]; }
- (void)setSignedIn:(BOOL)v { [NSUserDefaults.standardUserDefaults setBool:v forKey:@"signedIn"]; }

- (NSString *)importClient:(NSURL *)file {
    NSData *d = [NSData dataWithContentsOfURL:file];
    if (![self readClient:d]) return L(@"This is not a Google OAuth client file of type “TVs and Limited Input devices”.");
    NSURL *to = self.clientFile;
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:to.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:NULL];
    [fm removeItemAtURL:to error:NULL];
    return [fm createFileAtPath:to.path contents:d attributes:@{NSFilePosixPermissions: @0600}] ? nil : L(@"Could not save the file.");
}

#pragma mark HTTP

- (void)send:(NSMutableURLRequest *)r completion:(void (^)(NSInteger code, id json, NSString *error))done {
    r.timeoutInterval = 20;
    r.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
        NSInteger code = e ? 0 : ((NSHTTPURLResponse *)resp).statusCode;
        dispatch_async(dispatch_get_main_queue(), ^{ done(code, j, e.localizedDescription); });
    }] resume];
}
- (void)post:(NSString *)path form:(NSDictionary *)f completion:(void (^)(NSInteger, id, NSString *))done {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[_auth stringByAppendingString:path]]];
    r.HTTPMethod = @"POST";
    [r setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [Form(f) dataUsingEncoding:NSUTF8StringEncoding];
    [self send:r completion:done];
}

#pragma mark Login

- (void)startLogin:(void (^)(NSString *, NSURL *))showCode completion:(void (^)(NSString *))done {
    NSUInteger login = ++_login;
    [self post:@"device/code" form:@{@"client_id": _clientID ?: @"", @"scope": kScope} completion:^(NSInteger code, id j, NSString *err) {
        if (login != self->_login) return;
        NSString *device = Str(j, @"device_code"), *user = Str(j, @"user_code");
        NSURL *page = [NSURL URLWithString:Str(j, @"verification_url") ?: @""];
        if (code != 200 || !device || !user) { done(err ?: [self explain:j code:code]); return; }
        if (![page.scheme isEqualToString:@"https"] || !([page.host isEqualToString:@"google.com"] || [page.host hasSuffix:@".google.com"]))
            page = [NSURL URLWithString:@"https://www.google.com/device"];
        showCode(user, page);
        double interval = [j[@"interval"] respondsToSelector:@selector(doubleValue)] ? MAX(1, [j[@"interval"] doubleValue]) : 5;
        double life = [j[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [j[@"expires_in"] doubleValue] : 900;
        [self poll:device every:interval until:[NSDate dateWithTimeIntervalSinceNow:life] login:login completion:done];
    }];
}

- (void)poll:(NSString *)device every:(double)s until:(NSDate *)end login:(NSUInteger)login completion:(void (^)(NSString *))done {
    dispatch_after(dispatch_time(0, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (login != self->_login) return;
        if (end.timeIntervalSinceNow <= 0) { done(L(@"The code expired. Try again.")); return; }
        [self post:@"token" form:@{@"client_id": self->_clientID, @"client_secret": self->_clientSecret, @"device_code": device,
                                   @"grant_type": @"urn:ietf:params:oauth:grant-type:device_code"} completion:^(NSInteger code, id j, NSString *err) {
            if (login != self->_login) return;
            NSString *e = Str(j, @"error"), *refresh = Str(j, @"refresh_token");
            if (code == 200 && refresh) {
                if (!SaveToken(refresh)) { done(L(@"Could not save the sign-in to the Keychain.")); return; }
                [self keep:j];
                self.signedIn = YES;
                done(nil);
            } else if (!code || [e isEqualToString:@"authorization_pending"]) [self poll:device every:s until:end login:login completion:done];
            else if ([e isEqualToString:@"slow_down"]) [self poll:device every:s + 5 until:end login:login completion:done];
            else if ([e isEqualToString:@"access_denied"]) done(L(@"Access was not authorized."));
            else if ([e isEqualToString:@"expired_token"]) done(L(@"The code expired. Try again."));
            else done([self explain:j code:code]);
        }];
    });
}
- (void)cancelLogin { _login++; }

- (NSString *)explain:(id)j code:(NSInteger)code {
    id e = Dic(j, @"error");
    NSString *m = Str(e, @"message") ?: Str(j, @"error_description") ?: Str(j, @"error");
    return m ? [NSString stringWithFormat:L(@"Google: %@"), m] : [NSString stringWithFormat:L(@"Google replied HTTP %ld"), (long)code];
}
- (void)keep:(id)j {
    _access = Str(j, @"access_token");
    _expires = [NSDate dateWithTimeIntervalSinceNow:[j[@"expires_in"] doubleValue] - 60];
}

- (void)forget { _access = nil; _expires = nil; self.signedIn = NO; }

- (void)signOut:(void (^)(void))done {
    _login++;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        NSString *t = LoadToken();
        DeleteToken();
        dispatch_async(dispatch_get_main_queue(), ^{
            [self forget];
            if (!t) { done(); return; }
            // Revoga também no Google; localmente a sessão já acabou, mesmo sem rede.
            [self post:@"revoke" form:@{@"token": t} completion:^(NSInteger c, id j, NSString *e) { done(); }];
        });
    });
}

- (void)withToken:(void (^)(NSString *token, NSString *error))done {
    if (_access && _expires.timeIntervalSinceNow > 0) { done(_access, nil); return; }
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ // o chaveiro pode pedir permissão ao usuário
        NSString *t = LoadToken();
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!t) { done(nil, L(@"Could not read the sign-in from the Keychain.")); return; }
            [self post:@"token" form:@{@"client_id": self->_clientID ?: @"", @"client_secret": self->_clientSecret ?: @"",
                                       @"refresh_token": t, @"grant_type": @"refresh_token"} completion:^(NSInteger code, id j, NSString *err) {
                if (code == 200 && Str(j, @"access_token")) { [self keep:j]; done(self->_access, nil); return; }
                if ([Str(j, @"error") isEqualToString:@"invalid_grant"]) {
                    [self forget]; DeleteToken();
                    done(nil, L(@"Your Google session has expired. Sign in again."));
                } else done(nil, err ?: [self explain:j code:code]);
            }];
        });
    });
}

#pragma mark YouTube Data API

- (void)get:(NSString *)path query:(NSDictionary *)q pages:(int)pages into:(NSMutableArray *)all completion:(void (^)(NSArray *, NSString *))done {
    [self withToken:^(NSString *token, NSString *error) {
        if (!token) { done(nil, error); return; }
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"%@%@?%@", self->_api, path, Form(q)]]];
        [r setValue:[@"Bearer " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
        [self send:r completion:^(NSInteger code, id j, NSString *err) {
            if (code != 200) { if (code == 401) self->_access = nil; done(nil, err ?: [self explain:j code:code]); return; }
            if ([j[@"items"] isKindOfClass:NSArray.class]) [all addObjectsFromArray:j[@"items"]];
            NSString *next = Str(j, @"nextPageToken");
            if (!next || pages <= 1) { done(all, nil); return; }
            NSMutableDictionary *n = [q mutableCopy]; n[@"pageToken"] = next;
            [self get:path query:n pages:pages - 1 into:all completion:done];
        }];
    }];
}

- (void)library:(void (^)(NSString *, NSArray<GEntry *> *, NSArray<GEntry *> *, NSString *))done {
    NSDictionary *base = @{@"part": @"snippet", @"mine": @"true", @"maxResults": @50};
    NSMutableDictionary *subs = [base mutableCopy]; subs[@"order"] = @"alphabetical";
    [self get:@"channels" query:base pages:1 into:[NSMutableArray array] completion:^(NSArray *me, NSString *e1) {
        if (!me) { done(nil, nil, nil, e1); return; }
        NSString *name = Str(Dic(me.firstObject, @"snippet"), @"title") ?: @"Google";
        [self get:@"playlists" query:base pages:4 into:[NSMutableArray array] completion:^(NSArray *pls, NSString *e2) {
            [self get:@"subscriptions" query:subs pages:10 into:[NSMutableArray array] completion:^(NSArray *chs, NSString *e3) {
                NSMutableArray *a = [NSMutableArray array], *b = [NSMutableArray array];
                for (id p in pls) {
                    GEntry *g = [GEntry new]; g.playlistID = Str(p, @"id"); g.title = Str(Dic(p, @"snippet"), @"title");
                    if (g.playlistID && g.title) [a addObject:g];
                }
                for (id c in chs) {
                    id s = Dic(c, @"snippet"); NSString *ch = Str(Dic(s, @"resourceId"), @"channelId");
                    if (![ch hasPrefix:@"UC"]) continue;
                    // Os envios do canal UCxxx ficam na lista UUxxx.
                    GEntry *g = [GEntry new]; g.playlistID = [@"UU" stringByAppendingString:[ch substringFromIndex:2]]; g.title = Str(s, @"title") ?: ch;
                    [b addObject:g];
                }
                done(name, a, b, pls && chs ? nil : e2 ?: e3);
            }];
        }];
    }];
}

- (void)videosIn:(NSString *)playlistID completion:(void (^)(NSArray<YTItem *> *, NSString *))done {
    [self get:@"playlistItems" query:@{@"part": @"snippet", @"playlistId": playlistID, @"maxResults": @50} pages:4 into:[NSMutableArray array]
   completion:^(NSArray *raw, NSString *error) {
        if (!raw) { done(nil, error); return; }
        NSMutableArray *a = [NSMutableArray array];
        for (id i in raw) {
            id s = Dic(i, @"snippet");
            NSString *vid = Str(Dic(s, @"resourceId"), @"videoId"), *owner = Str(s, @"videoOwnerChannelTitle");
            if (vid && owner) [a addObject:[[YTItem alloc] initWithID:vid title:Str(s, @"title") channel:owner]]; // sem dono = apagado ou privado
        }
        done(a.count ? a : nil, a.count ? nil : L(@"Empty list"));
    }];
}
@end
