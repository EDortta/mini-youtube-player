# Todo L(@"...") precisa existir nas traduções, com os mesmos formatos, e sem sobras.
import glob, io, re, sys
used = set()
for f in glob.glob('src/*.m'): used |= set(re.findall(r'\bL\(@"([^"]*)"\)', io.open(f, encoding='utf-8').read()))
bad = 0
for lang in ('en', 'pt', 'es'):
    t = dict(re.findall(r'^"([^"]*)" = "([^"]*)";$', io.open('res/%s.lproj/Localizable.strings' % lang, encoding='utf-8').read(), re.M))
    for k in used ^ set(t): bad += 1; print(lang, 'falta' if k in used else 'sobra', repr(k))
    for k, v in t.items():
        if re.findall(r'%\w*@?', k) != re.findall(r'%\w*@?', v): bad += 1; print(lang, 'formato', repr(k))
print('textos: %d, problemas: %d' % (len(used), bad)); sys.exit(bool(bad))
