#import "RemoteServer.h"
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/in.h>
#import <stdatomic.h>
#import <sys/socket.h>

enum { kMaxRequest = 16384, kMaxClients = 16 };

@implementation RemoteServer {
    dispatch_source_t _source;
    NSString *_token;
    atomic_int _clients;
}

+ (BOOL)isLocal:(uint32_t)a {
    return a >> 24 == 127 || a >> 24 == 10 || a >> 20 == 0xAC1 || a >> 16 == 0xC0A8 || a >> 16 == 0xA9FE;
}

+ (NSString *)newToken {
    uint8_t b[16];
    arc4random_buf(b, sizeof b);
    NSMutableString *s = [NSMutableString string];
    for (size_t i = 0; i < sizeof b; i++) [s appendFormat:@"%02x", b[i]];
    return s;
}

+ (NSArray<NSString *> *)addresses {
    // "Conectar" um socket UDP não envia nada; só revela a interface da rota padrão.
    uint32_t main = 0;
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_port = htons(53), .sin_addr.s_addr = inet_addr("8.8.8.8")};
    socklen_t n = sizeof a;
    if (fd >= 0) {
        if (connect(fd, (struct sockaddr *)&a, n) == 0 && getsockname(fd, (struct sockaddr *)&a, &n) == 0) main = a.sin_addr.s_addr;
        close(fd);
    }
    NSMutableArray *out = [NSMutableArray array];
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list)) return out;
    for (struct ifaddrs *i = list; i; i = i->ifa_next) {
        if (!i->ifa_addr || i->ifa_addr->sa_family != AF_INET || !(i->ifa_flags & IFF_UP) || (i->ifa_flags & (IFF_LOOPBACK | IFF_POINTOPOINT))) continue;
        struct in_addr ip = ((struct sockaddr_in *)i->ifa_addr)->sin_addr;
        if (![self isLocal:ntohl(ip.s_addr)]) continue;
        NSString *s = @(inet_ntoa(ip));
        if (ip.s_addr == main) [out insertObject:s atIndex:0]; else [out addObject:s];
    }
    freeifaddrs(list);
    return out;
}

- (BOOL)running { return _source != nil; }

- (BOOL)startWithToken:(NSString *)token preferredPort:(uint16_t)port {
    [self stop];
    int fd = socket(AF_INET, SOCK_STREAM, 0), on = 1;
    if (fd < 0) return NO;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
    struct sockaddr_in a = {.sin_len = sizeof a, .sin_family = AF_INET, .sin_port = htons(port), .sin_addr.s_addr = INADDR_ANY};
#ifdef TESTING
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK); // não aciona o aviso do firewall nos testes
#endif
    socklen_t n = sizeof a;
    if (bind(fd, (struct sockaddr *)&a, n)) { a.sin_port = 0; if (bind(fd, (struct sockaddr *)&a, n)) { close(fd); return NO; } }
    if (listen(fd, 16) || getsockname(fd, (struct sockaddr *)&a, &n)) { close(fd); return NO; }
    _port = ntohs(a.sin_port);
    @synchronized (self) { _token = [token copy]; }
    _source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, fd, 0, dispatch_get_global_queue(0, 0));
    __weak RemoteServer *me = self;
    dispatch_source_set_event_handler(_source, ^{ [me accept:fd]; });
    dispatch_source_set_cancel_handler(_source, ^{ close(fd); });
    dispatch_resume(_source);
    return YES;
}

- (void)stop {
    if (_source) dispatch_source_cancel(_source);
    _source = nil;
    @synchronized (self) { _token = nil; }
}

- (void)accept:(int)listening {
    struct sockaddr_in peer; socklen_t n = sizeof peer;
    int fd = accept(listening, (struct sockaddr *)&peer, &n);
    if (fd < 0) return;
    if (![RemoteServer isLocal:ntohl(peer.sin_addr.s_addr)] || atomic_fetch_add(&_clients, 1) >= kMaxClients) {
        if ([RemoteServer isLocal:ntohl(peer.sin_addr.s_addr)]) atomic_fetch_sub(&_clients, 1);
        close(fd);
        return;
    }
    int on = 1;
    struct timeval tv = {5, 0};
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        [self serve:fd];
        close(fd);
        atomic_fetch_sub(&self->_clients, 1);
    });
}

static void Reply(int fd, int code, NSString *type, NSData *body) {
    NSString *reason = code == 200 ? @"OK" : code == 401 ? @"Unauthorized" : code == 404 ? @"Not Found" : @"Bad Request";
    NSString *h = [NSString stringWithFormat:@"HTTP/1.1 %d %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\nConnection: close\r\nCache-Control: no-store\r\n"
        "X-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; img-src 'self' https://i.ytimg.com; manifest-src 'self'; "
        "style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'\r\n\r\n",
        code, reason, type, (unsigned long)body.length];
    NSMutableData *d = [[h dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    if (body) [d appendData:body];
    const char *p = d.bytes; size_t n = d.length;
    while (n) { ssize_t w = write(fd, p, n); if (w <= 0) return; p += w; n -= w; }
}
static void JSON(int fd, id o) { Reply(fd, 200, @"application/json; charset=utf-8", [NSJSONSerialization dataWithJSONObject:o options:0 error:NULL]); }

static BOOL Same(NSString *a, NSString *b) { // tempo constante
    const char *x = a.UTF8String, *y = b.UTF8String;
    if (!x || !y || strlen(x) != strlen(y)) return NO;
    unsigned diff = 0;
    for (; *x; x++, y++) diff |= (unsigned char)(*x ^ *y);
    return diff == 0;
}

- (void)serve:(int)fd { @autoreleasepool {
    NSMutableData *in = [NSMutableData data];
    NSData *sep = [NSData dataWithBytes:"\r\n\r\n" length:4];
    NSRange end = {NSNotFound, 0};
    NSUInteger need = 0;
    NSArray *lines = nil;
    NSMutableDictionary *head = [NSMutableDictionary dictionary];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
    for (;;) {
        if (end.location == NSNotFound && (end = [in rangeOfData:sep options:0 range:NSMakeRange(0, in.length)]).location != NSNotFound) {
            lines = [[[NSString alloc] initWithData:[in subdataWithRange:NSMakeRange(0, end.location)] encoding:NSISOLatin1StringEncoding] componentsSeparatedByString:@"\r\n"];
            for (NSString *l in lines) {
                NSRange c = [l rangeOfString:@":"];
                if (c.location != NSNotFound)
                    head[[l substringToIndex:c.location].lowercaseString] = [[l substringFromIndex:c.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            }
            NSInteger len = [head[@"content-length"] integerValue];
            if (len < 0 || len > kMaxRequest) { Reply(fd, 400, @"text/plain", nil); return; }
            need = NSMaxRange(end) + len;
        }
        if (need && in.length >= need) break;
        char buf[4096];
        ssize_t r = in.length < 2 * kMaxRequest && deadline.timeIntervalSinceNow > 0 ? read(fd, buf, sizeof buf) : 0;
        if (r <= 0) return;
        [in appendBytes:buf length:r];
    }
    NSArray *req = [lines.firstObject componentsSeparatedByString:@" "];
    if (req.count < 2) { Reply(fd, 400, @"text/plain", nil); return; }
    BOOL get = [req[0] isEqualToString:@"GET"], post = [req[0] isEqualToString:@"POST"];
    NSString *path = [req[1] componentsSeparatedByString:@"?"].firstObject;

    NSArray *file = get ? self.files[path] : nil;
    if (file) { Reply(fd, 200, file[0], file[1]); return; }
    if (![path hasPrefix:@"/api/"]) { Reply(fd, 404, @"text/plain", nil); return; }
    NSString *token;
    @synchronized (self) { token = _token; }
    // Cabeçalho próprio (não cookie): outro site aberto no celular não consegue forjar o pedido.
    if (!token || !Same(head[@"x-token"], token)) { Reply(fd, 401, @"text/plain", nil); return; }

    __block id out = nil;
    if (get && [path isEqualToString:@"/api/state"]) dispatch_sync(dispatch_get_main_queue(), ^{ out = self.onState(); });
    else if (get && [path isEqualToString:@"/api/list"]) dispatch_sync(dispatch_get_main_queue(), ^{ out = self.onList(); });
    else if (get && [path isEqualToString:@"/api/tracks"]) dispatch_sync(dispatch_get_main_queue(), ^{ out = self.onTracks(); });
    else if (post && [path isEqualToString:@"/api/cmd"]) {
        id j = [NSJSONSerialization JSONObjectWithData:[in subdataWithRange:NSMakeRange(NSMaxRange(end), need - NSMaxRange(end))] options:0 error:NULL];
        NSString *cmd = [j isKindOfClass:NSDictionary.class] ? j[@"cmd"] : nil;
        if (![cmd isKindOfClass:NSString.class]) { Reply(fd, 400, @"text/plain", nil); return; }
        dispatch_sync(dispatch_get_main_queue(), ^{
            // "pair" vem só da página aberta pelo QR; as consultas de quem já está pareado não contam.
            if ([cmd isEqualToString:@"pair"]) self.onClient(); else self.onCommand(cmd, j[@"value"]);
            out = self.onState();
        });
    }
    if (out) JSON(fd, out); else Reply(fd, 404, @"text/plain", nil);
} }
@end
