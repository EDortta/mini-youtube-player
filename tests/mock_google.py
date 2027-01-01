# Google OAuth + YouTube Data API simulados (Python 2.7 e 3). uso: mock_google.py porta
import json, sys
try:
    from http.server import BaseHTTPRequestHandler, HTTPServer
    from urllib.parse import parse_qs, urlparse
except ImportError:
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer
    from urlparse import parse_qs, urlparse
S = {'polls': 0, 'token': 0, 'revoked': False}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, code, o):
        b = json.dumps(o).encode('utf-8'); self.send_response(code)
        self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def grant(self, extra):
        S['token'] += 1; self.out(200, dict(access_token='at%d' % S['token'], expires_in=30, token_type='Bearer', **extra)) # 30 s: sempre exige renovar
    def do_POST(self):
        q = dict((k, v[0]) for k, v in parse_qs(self.rfile.read(int(self.headers['Content-Length'])).decode()).items())
        p = urlparse(self.path).path
        if p == '/device/code':
            ok = q.get('client_id') == 'cid' and q.get('scope', '').endswith('youtube.readonly')
            return self.out(200 if ok else 401, dict(device_code='dev/1', user_code='ABCD-EFGH', verification_url='https://www.google.com/device', interval=1, expires_in=60) if ok else {'error': 'invalid_client'})
        if p == '/revoke': S['revoked'] = q.get('token') == 'r/t+1'; return self.out(200, {})
        if q.get('client_secret') != 's&c=1': return self.out(401, {'error': 'invalid_client'})
        if q.get('device_code') == 'dev/1':
            S['polls'] += 1
            return self.out(428, {'error': 'authorization_pending'}) if S['polls'] < 3 else self.grant({'refresh_token': 'r/t+1'})
        if q.get('refresh_token') == 'r/t+1' and not S['revoked']: return self.grant({})
        self.out(400, {'error': 'invalid_grant', 'error_description': 'Token revoked'})
    def do_GET(self):
        u = urlparse(self.path); q = dict((k, v[0]) for k, v in parse_qs(u.query).items()); p = u.path
        if p == '/state': return self.out(200, S)
        if self.headers.get('Authorization') != 'Bearer at%d' % S['token']: return self.out(401, {'error': {'message': 'Invalid Credentials'}})
        v = lambda i, t, o=u'Canal': {'snippet': dict({'title': t, 'resourceId': {'videoId': i}}, **({'videoOwnerChannelTitle': o} if o else {}))}
        if p == '/channels': return self.out(200, {'items': [{'id': 'UCme', 'snippet': {'title': 'Conta de Teste'}}]})
        if p == '/playlists': return self.out(200, {'items': [{'id': 'PLx', 'snippet': {'title': 'Samba'}}]})
        if p == '/subscriptions': return self.out(200, {'items': [{'snippet': {'title': 'Canal A', 'resourceId': {'channelId': 'UCabc'}}}]})
        if p == '/playlistItems' and q.get('playlistId') == 'LL':
            if 'pageToken' not in q: return self.out(200, {'items': [v('2jNQ1bKSX34', 'Falsa Baiana'), v('x', 'Deleted video', None)], 'nextPageToken': 'p2'})
            return self.out(200, {'items': [v('YE7VzlLtp-4', 'Big Buck Bunny')]})
        self.out(404, {'error': {'message': 'not found'}})
HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
