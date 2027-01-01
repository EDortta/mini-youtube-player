#import <Cocoa/Cocoa.h>
typedef NS_ENUM(NSInteger, Icon) { IconPlay, IconPause, IconBack, IconForward, IconLink, IconClock, IconSearch, IconVolume, IconNext, IconPerson, IconPhone, IconCaptions };
/// Ícone 16x16 desenhado em vetor (o OS X 10.11 não tem SF Symbols); segue a cor do sistema.
NSImage *IconImage(Icon icon);
/// Versão no azul do sistema, para botões ligados.
NSImage *IconTinted(NSImage *icon);
/// Azul dos controles do OS X (NSColor não o oferece no SDK 10.12).
NSColor *OnColor(void);
