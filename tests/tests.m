#import "../src/YTLink.h"
#import "../src/YTStream.h"
#import "../src/YTList.h"
static int fails, total;
static void ok(BOOL c, NSString *what) { total++; if (!c) { fails++; printf("FALHOU: %s\n", what.UTF8String); } }
static void link_(NSString *in, NSString *vid, NSInteger t) {
    YTLink *l = [YTLink linkFromText:in];
    ok(vid ? ([l.videoID isEqualToString:vid] && l.start == t) : l == nil,
       [NSString stringWithFormat:@"%@ -> %@ @%ld", in, l.videoID, (long)l.start]);
}
int main(void) { @autoreleasepool {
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
    NSString *p = [YTStream playlistFromMaster:m maxHeight:480];
    ok([p rangeOfString:@"https://x/480\n"].length && [p rangeOfString:@"a234"].length, @"480 com audio");
    ok(![p rangeOfString:@"a233"].length && ![p rangeOfString:@"vtt"].length && ![p rangeOfString:@"vp9"].length && ![p rangeOfString:@"720"].length, @"480 sem o resto");
    ok([[YTStream playlistFromMaster:m maxHeight:360] rangeOfString:@"240hi"].length, @"360 cai para 240 melhor audio");
    ok([[YTStream playlistFromMaster:m maxHeight:100] rangeOfString:@"240hi"].length, @"nada cabe: menor");
    ok([[YTStream playlistFromMaster:m maxHeight:720] rangeOfString:@"https://x/720"].length, @"720");
    ok([YTStream playlistFromMaster:@"#EXTM3U\n" maxHeight:480] == nil, @"vazio");
    printf("%d testes, %d falhas\n", total, fails);
    return fails != 0;
} }
