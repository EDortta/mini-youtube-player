#import <Cocoa/Cocoa.h>
typedef NS_ENUM(NSInteger, Icon) { IconPlay, IconPause, IconBack, IconForward, IconLink, IconClock, IconSearch, IconVolume, IconNext, IconPerson, IconPhone };
/// Ícone 16x16 desenhado em vetor (o OS X 10.11 não tem SF Symbols); segue a cor do sistema.
NSImage *IconImage(Icon icon);
