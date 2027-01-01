#import "../src/YTLink.h"
#import "../src/YTStream.h"
#import "../src/YTList.h"
#import "../src/YTCaptions.h"
#import "../src/GAccount.h"
#import "../src/RemoteServer.h"
static int fails, total;
static void ok(BOOL c, NSString *what) { total++; if (!c) { fails++; printf("FALHOU: %s\n", what.UTF8String); } }
static void link_(NSString *in, NSString *vid, NSInteger t) {
    YTLink *l = [YTLink linkFromText:in];
    ok(vid ? ([l.videoID isEqualToString:vid] && l.start == t) : l == nil,
       [NSString stringWithFormat:@"%@ -> %@ @%ld", in, l.videoID, (long)l.start]);
}
// Gira a fila principal ate o bloco chamar o sinal.
static void wait_(void (^b)(dispatch_block_t signal)) {
    __block BOOL done = NO;
    b(^{ done = YES; });
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:20];
    while (!done && end.timeIntervalSinceNow > 0) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    ok(done, @"resposta dentro do prazo");
}
static id state(NSString *k) {
    NSData *d = [NSData dataWithContentsOfURL:[NSURL URLWithString:[@(getenv("MINITUBE_GOOGLE_BASE")) stringByAppendingString:@"state"]]];
    return d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL][k] : nil;
}
static void account(void) {
    NSString *json = [NSTemporaryDirectory() stringByAppendingPathComponent:@"minitube-client-test.json"];
    GAccount *a = [GAccount new];
    ok(!a.configured && !a.signedIn, @"comeca sem conta");
    [@"{\"web\":{}}" writeToFile:json atomically:YES encoding:4 error:NULL];
    ok([a importClient:[NSURL fileURLWithPath:json]] != nil && !a.configured, @"recusa json errado");
    [@"{\"installed\":{\"client_id\":\"cid\",\"client_secret\":\"s&c=1\"}}" writeToFile:json atomically:YES encoding:4 error:NULL];
    ok([a importClient:[NSURL fileURLWithPath:json]] == nil && a.configured, @"importa cliente");
    [NSFileManager.defaultManager removeItemAtPath:json error:NULL];
    ok([[NSFileManager.defaultManager attributesOfItemAtPath:@(getenv("MINITUBE_CLIENT")) error:NULL].fileType length] &&
       [NSFileManager.defaultManager attributesOfItemAtPath:@(getenv("MINITUBE_CLIENT")) error:NULL].filePosixPermissions == 0600, @"cliente 0600");

    __block NSString *shown = nil;
    wait_(^(dispatch_block_t s) { [a startLogin:^(NSString *c, NSURL *p) { shown = [NSString stringWithFormat:@"%@ %@", c, p]; }
        completion:^(NSString *e) { ok(e == nil, e ?: @"login"); s(); }]; });
    ok([shown isEqualToString:@"ABCD-EFGH https://www.google.com/device"], shown ?: @"sem codigo");
    ok(a.signedIn && [state(@"polls") intValue] == 3, @"esperou a autorizacao");

    GAccount *b = [GAccount new]; // como ao reabrir o app: le do chaveiro e renova
    wait_(^(dispatch_block_t s) { [b library:^(NSString *n, NSArray<GEntry *> *p, NSArray<GEntry *> *c, NSString *e) {
        ok(!e && [n isEqualToString:@"Conta de Teste"], e ?: @"nome");
        ok(p.count == 1 && [p[0].playlistID isEqualToString:@"PLx"], @"listas");
        ok(c.count == 1 && [c[0].playlistID isEqualToString:@"UUabc"], @"inscricoes");
        s(); }]; });
    wait_(^(dispatch_block_t s) { [b videosIn:@"LL" completion:^(NSArray<YTItem *> *i, NSString *e) {
        ok(i.count == 2 && [i[1].videoID isEqualToString:@"YE7VzlLtp-4"], e ?: @"curtidos: paginas, sem apagados"); s(); }]; });
    wait_(^(dispatch_block_t s) { [b signOut:^{ s(); }]; });
    ok(!b.signedIn && [state(@"revoked") boolValue], @"saiu e revogou");
    wait_(^(dispatch_block_t s) { [[GAccount new] videosIn:@"LL" completion:^(NSArray *i, NSString *e) { ok(!i && e, @"sem credencial apos sair"); s(); }]; });

    __block BOOL late = NO;
    [a startLogin:^(NSString *c, NSURL *p) { late = YES; } completion:^(NSString *e) { late = YES; }];
    [a cancelLogin];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]];
    ok(!late, @"login cancelado nao responde");
}
static NSInteger http(RemoteServer *r, NSString *method, NSString *path, NSString *token, NSString *body, __strong id *json) {
    NSMutableURLRequest *q = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%d%@", r.port, path]]];
    q.HTTPMethod = method; q.timeoutInterval = 5;
    if (token) [q setValue:token forHTTPHeaderField:@"X-Token"];
    if (body) q.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
    __block NSInteger code = 0; __block NSData *data = nil;
    wait_(^(dispatch_block_t s) { [[NSURLSession.sharedSession dataTaskWithRequest:q completionHandler:^(NSData *d, NSURLResponse *x, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{ code = ((NSHTTPURLResponse *)x).statusCode; data = d; s(); }); }] resume]; });
    if (json) *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return code;
}
static void remote(void) {
    ok([RemoteServer isLocal:0xC0A84704] && [RemoteServer isLocal:0x0A000001] && [RemoteServer isLocal:0xAC1F0001], @"ips privados");
    ok(![RemoteServer isLocal:0x08080808] && ![RemoteServer isLocal:0xAC200001] && ![RemoteServer isLocal:0xC0A90001], @"ips publicos recusados");
    NSString *t = [RemoteServer newToken], *t2 = [RemoteServer newToken];
    ok(t.length == 32 && ![t isEqualToString:t2], @"segredo");
    RemoteServer *r = [RemoteServer new];
    __block NSString *cmd = nil; __block id val = nil; __block int seen = 0;
    r.files = @{@"/": @[@"text/html", [@"<html>" dataUsingEncoding:4]]};
    r.onState = ^{ return @{@"title": @"ã"}; }; r.onList = ^{ return @[@{@"id": @"x"}]; }; r.onTracks = ^{ return @{@"cc": @[]}; };
    r.onCommand = ^(NSString *c, id v) { cmd = c; val = v; }; r.onClient = ^{ seen++; };
    ok([r startWithToken:t preferredPort:0] && r.running && r.port, @"servidor liga");
    id j = nil;
    ok(http(r, @"GET", @"/", nil, nil, NULL) == 200, @"pagina sem segredo");
    ok(http(r, @"GET", @"/api/state", nil, nil, NULL) == 401 && http(r, @"GET", @"/api/state", t2, nil, NULL) == 401, @"api exige o segredo");
    ok(http(r, @"POST", @"/api/cmd", t2, @"{\"cmd\":\"toggle\"}", NULL) == 401 && !cmd && !seen, @"comando sem segredo nao executa");
    ok(http(r, @"GET", @"/api/state", t, nil, &j) == 200 && [j[@"title"] isEqualToString:@"ã"] && seen == 0, @"estado; consulta nao fecha o QR");
    ok(http(r, @"POST", @"/api/cmd", t, @"{\"cmd\":\"pair\"}", NULL) == 200 && seen == 1 && !cmd, @"ler o QR avisa o app");
    ok(http(r, @"GET", @"/api/list", t, nil, &j) == 200 && [j count] == 1, @"lista");
    ok(http(r, @"POST", @"/api/cmd", t, @"{\"cmd\":\"open\",\"value\":\"sá\"}", &j) == 200 && [cmd isEqualToString:@"open"] && [val isEqualToString:@"sá"], @"comando");
    ok(http(r, @"POST", @"/api/cmd", t, @"lixo", NULL) == 400 && http(r, @"GET", @"/api/tracks", t, nil, NULL) == 200 && http(r, @"GET", @"/api/tracks", nil, nil, NULL) == 401 && http(r, @"GET", @"/etc/passwd", t, nil, NULL) == 404 && http(r, @"GET", @"/../client.json", nil, nil, NULL) == 404, @"pedidos invalidos");
    ok(http(r, @"POST", @"/api/cmd", t, [@"" stringByPaddingToLength:20000 withString:@"x" startingAtIndex:0], NULL) != 200, @"corpo grande demais");
    [r startWithToken:t2 preferredPort:0];
    ok(http(r, @"GET", @"/api/state", t, nil, NULL) == 401 && http(r, @"GET", @"/api/state", t2, nil, NULL) == 200, @"desconectar celulares troca o segredo");
    [r stop];
    ok(!r.running && http(r, @"GET", @"/", nil, nil, NULL) == 0, @"desligado nao responde");
}
static void tracks(void) {
    NSMutableString *m = [NSMutableString stringWithString:@"#EXTM3U\n"];
    for (NSString *g in @[@"233", @"234"]) for (NSArray *t in @[@[@"es", @"Español - dubbed", @"es.3"], @[@"pt", @"Português - dubbed", @"pt.3"], @[@"en-US", @"American English - original", @"en-US.4"]])
        [m appendFormat:@"#EXT-X-MEDIA:URI=\"https://x/%@/%@\",TYPE=AUDIO,GROUP-ID=\"%@\",LANGUAGE=\"%@\",NAME=\"%@\",YT-EXT-AUDIO-CONTENT-ID=\"%@\",DEFAULT=NO,AUTOSELECT=YES\n", g, t[2], g, t[0], t[1], t[2]];
    [m appendString:@"#EXT-X-STREAM-INF:BANDWIDTH=9,CODECS=\"avc1.4D,mp4a\",RESOLUTION=640x360,AUDIO=\"234\",SUBTITLES=\"vtt\"\nhttps://x/v\n"];
    NSArray<YTTrack *> *a = [YTStream audioFromMaster:m];
    ok(a.count == 3 && a[0].original && [a[0].ID isEqualToString:@"en-US.4"] && !a[1].original, @"audio: original primeiro, sem repetir grupos");
    ok([[YTTrack in:a language:@"pt-BR"].ID isEqualToString:@"pt.3"] && ![YTTrack in:a language:@"fr"] && ![YTTrack in:a language:@""], @"audio por idioma");
    NSString *p = [YTStream playlistFromMaster:m maxHeight:480 audio:nil];
    ok([p rangeOfString:@"234/en-US.4"].length && [p componentsSeparatedByString:@"EXT-X-MEDIA"].count == 2 && [p rangeOfString:@"DEFAULT=YES"].length, @"sem escolha toca a original");
    ok([[YTStream playlistFromMaster:m maxHeight:480 audio:@"pt.3"] rangeOfString:@"234/pt.3"].length, @"audio escolhido");
    ok([[YTStream playlistFromMaster:m maxHeight:480 audio:@"zz"] rangeOfString:@"234/en-US.4"].length, @"audio inexistente cai na original");

    id (^cc)(NSString *, NSString *, NSString *, id) = ^(NSString *vss, NSString *l, NSString *url, id kind) { return @{@"vssId": vss, @"languageCode": l, @"baseUrl": url, @"kind": kind, @"name": @{@"runs": @[@{@"text": l}]}}; };
    NSString *u = @"https://www.youtube.com/api/timedtext?v=x";
    NSArray<YTTrack *> *c = [YTStream captionsFromPlayer:@{@"captions": @{@"playerCaptionsTracklistRenderer": @{@"captionTracks":
        @[cc(@"a.en", @"en", u, @"asr"), cc(@".en-GB", @"en-GB", u, @""), cc(@".xx", @"xx", @"https://evil.com/?", @""), cc(@".yy", @"yy", @"http://www.youtube.com/?", @""), @1]}}}];
    ok(c.count == 2 && c[0].automatic && [c[0].url.query hasSuffix:@"fmt=json3"], @"legendas: so https do youtube");
    ok([[YTTrack in:c language:@"en"].ID isEqualToString:@".en-GB"], @"legenda manual antes da automatica");
    ok([YTStream captionsFromPlayer:@{}].count == 0 && [YTStream captionsFromPlayer:nil].count == 0, @"sem legendas");

    NSString *j = @"{\"events\":[{\"tStartMs\":0,\"dDurationMs\":90000},{\"tStartMs\":1000,\"dDurationMs\":3000,\"segs\":[{\"utf8\":\"um\"},{\"utf8\":\" dois\"}]},"
        "{\"tStartMs\":2000,\"dDurationMs\":100,\"aAppend\":1,\"segs\":[{\"utf8\":\"\\n\"}]},{\"tStartMs\":3000,\"dDurationMs\":3000,\"segs\":[{\"utf8\":\"\u200btres\"}]},7,{\"tStartMs\":\"x\",\"segs\":[1]}]}";
    YTCaptions *k = [YTCaptions captionsFromJSON:[j dataUsingEncoding:4]];
    ok(![k textAt:0.5] && [[k textAt:1] isEqualToString:@"um dois"] && [[k textAt:3.5] isEqualToString:@"um dois\ntres"] && [[k textAt:4] isEqualToString:@"tres"] && ![k textAt:6], @"texto por tempo");
    ok(![YTCaptions captionsFromJSON:nil] && ![YTCaptions captionsFromJSON:[@"<html>" dataUsingEncoding:4]] && ![YTCaptions captionsFromJSON:[@"{\"events\":[]}" dataUsingEncoding:4]], @"legenda invalida ou vazia");
}

int main(void) { @autoreleasepool {
    tracks();
    NSString *v = @"2jNQ1bKSX34";
    link_(@"https://www.youtube.com/watch?v=2jNQ1bKSX34", v, 0);
    link_(@"  https://youtu.be/2jNQ1bKSX34?si=abc&t=75\n", v, 75);
    link_(@"https://m.youtube.com/watch?app=desktop&v=2jNQ1bKSX34&t=1m30s", v, 90);
    link_(@"https://www.youtube.com/watch?v=2jNQ1bKSX34&list=PLx&index=2#t=1h2m3s", v, 3723);
    link_(@"https://www.youtube-nocookie.com/embed/2jNQ1bKSX34?start=12", v, 12);
    link_(@"https://youtube.com/shorts/2jNQ1bKSX34", v, 0);
    link_(@"https://www.youtube.com/live/2jNQ1bKSX34?t=5s", v, 5);
    link_(@"youtu.be/2jNQ1bKSX34", v, 0);
    link_(@"2jNQ1bKSX34", v, 0);
    link_(@"olha isso: https://youtu.be/2jNQ1bKSX34?t=9 muito bom", v, 9);
    link_(@"https://www.google.com/url?sa=t&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D2jNQ1bKSX34%26t%3D30&usg=x", v, 30);
    link_(@"https://www.youtube.com/attribution_link?a=x&u=%2Fwatch%3Fv%3D2jNQ1bKSX34%26feature%3Dshare", v, 0);
    link_(@"https://example.com/watch?v=2jNQ1bKSX34", nil, 0);
    link_(@"https://notyoutube.com/watch?v=2jNQ1bKSX34", nil, 0);
    link_(@"https://www.youtube.com/", nil, 0);
    link_(@"", nil, 0);
    ok([YTLink secondsFromString:@"1:02:03"] == 3723, @"1:02:03");
    ok([[YTLink URLStringForID:v at:0] isEqualToString:@"https://www.youtube.com/watch?v=2jNQ1bKSX34"], @"url inicio");
    link_([YTLink URLStringForID:v at:83], v, 83);

    YTLink *pl = [YTLink linkFromText:@"https://www.youtube.com/watch?v=2jNQ1bKSX34&list=PLabc-_1&index=3&t=7"];
    ok([pl.videoID isEqualToString:v] && [pl.listID isEqualToString:@"PLabc-_1"] && pl.start == 7, @"video + lista");
    pl = [YTLink linkFromText:@"https://www.youtube.com/playlist?list=PLabc"];
    ok(pl && !pl.videoID && [pl.listID isEqualToString:@"PLabc"], @"so lista");
    ok([YTLink linkFromText:@"https://youtu.be/2jNQ1bKSX34"].listID == nil, @"sem lista");
    link_(@"falsabaiana", nil, 0); // 11 letras: pesquisa, nao id
    link_(@"falsa baiana", nil, 0);
    NSArray *its = [YTList itemsIn:@{@"c": @[@{@"videoRenderer": @{@"videoId": @"A", @"title": @{@"runs": @[@{@"text": @"x"}, @{@"text": @"y"}]}, @"lengthText": @{@"simpleText": @"1:02"}}},
        @{@"adRenderer": @{}}, @{@"videoRenderer": @{@"videoId": @"B"}}, @{@"videoRenderer": @{}}]} key:@"videoRenderer"];
    ok(its.count == 2 && [((YTItem *)its[0]).title isEqualToString:@"xy"] && [((YTItem *)its[0]).length isEqualToString:@"1:02"] && [((YTItem *)its[1]).videoID isEqualToString:@"B"], @"itens da lista");

    NSString *m = @"#EXTM3U\n"
        "#EXT-X-MEDIA:URI=\"https://x/a233\",TYPE=AUDIO,GROUP-ID=\"233\",NAME=\"D\"\n"
        "#EXT-X-MEDIA:URI=\"https://x/a234\",TYPE=AUDIO,GROUP-ID=\"234\",NAME=\"D\"\n"
        "#EXT-X-MEDIA:URI=\"https://x/s\",TYPE=SUBTITLES,GROUP-ID=\"vtt\",NAME=\"E\"\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=300,CODECS=\"avc1.4D4015,mp4a.40.5\",RESOLUTION=426x240,AUDIO=\"233\",SUBTITLES=\"vtt\"\nhttps://x/240lo\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=400,CODECS=\"avc1.4D4015,mp4a.40.2\",RESOLUTION=426x240,AUDIO=\"234\",SUBTITLES=\"vtt\"\nhttps://x/240hi\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=1188,CODECS=\"avc1.4D401E,mp4a.40.2\",RESOLUTION=854x480,AUDIO=\"234\",SUBTITLES=\"vtt\"\nhttps://x/480\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=2566,CODECS=\"avc1.4D401F,mp4a.40.2\",RESOLUTION=1280x720,AUDIO=\"234\",SUBTITLES=\"vtt\"\nhttps://x/720\n"
        "#EXT-X-STREAM-INF:BANDWIDTH=1100,CODECS=\"vp09.00.30.08,mp4a.40.2\",RESOLUTION=854x480,AUDIO=\"234\"\nhttps://x/vp9\n";
    NSString *p = [YTStream playlistFromMaster:m maxHeight:480 audio:nil];
    ok([p rangeOfString:@"https://x/480\n"].length && [p rangeOfString:@"a234"].length, @"480 com audio");
    ok(![p rangeOfString:@"a233"].length && ![p rangeOfString:@"vtt"].length && ![p rangeOfString:@"vp9"].length && ![p rangeOfString:@"720"].length, @"480 sem o resto");
    ok([[YTStream playlistFromMaster:m maxHeight:360 audio:nil] rangeOfString:@"240hi"].length, @"360 cai para 240 melhor audio");
    ok([[YTStream playlistFromMaster:m maxHeight:100 audio:nil] rangeOfString:@"240hi"].length, @"nada cabe: menor");
    ok([[YTStream playlistFromMaster:m maxHeight:720 audio:nil] rangeOfString:@"https://x/720"].length, @"720");
    ok([YTStream playlistFromMaster:@"#EXTM3U\n" maxHeight:480 audio:nil] == nil, @"vazio");
    remote();
    if (getenv("MINITUBE_GOOGLE_BASE")) account();
    printf("%d testes, %d falhas\n", total, fails);
    return fails != 0;
} }
