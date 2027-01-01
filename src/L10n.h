#import <Foundation/Foundation.h>

/// Texto da interface. A chave é o texto em inglês; traduções em res/pt.lproj e res/es.lproj (rioplatense).
#define L(s) NSLocalizedString(s, nil)

/// Idioma e país enviados ao YouTube, para que títulos e mensagens venham no idioma da interface.
static inline NSString *YTLanguage(void) {
    NSString *l = NSBundle.mainBundle.preferredLocalizations.firstObject;
    return [l hasPrefix:@"pt"] ? @"pt" : [l hasPrefix:@"es"] ? @"es-419" : @"en";
}
static inline NSString *YTCountry(void) {
    NSString *c = [NSLocale.currentLocale objectForKey:NSLocaleCountryCode];
    return c.length == 2 ? c : @"US";
}
