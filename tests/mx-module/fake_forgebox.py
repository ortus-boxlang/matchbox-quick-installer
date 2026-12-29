#!/usr/bin/env python3
"""A tiny ForgeBox stand in for the mx-module tests.

Usage: fake_forgebox.py <port-file>
Serves /api/v1/entry/<slug>/latest, /entry/<slug>/versions, /entry/<slug>/versions/<version>,
/install/<slug>/<version> and /files/<slug>-<version>.zip for the modules defined in MODULES.
"""
import http.server
import io
import json
import sys
import zipfile

# slug -> {version: box.json}
MODULES = {
    "tool-app": {
        "1.0.0": {"name": "Tool App", "slug": "tool-app", "version": "1.0.0", "dependencies": {"helper-lib": "*"},
                  "boxlang": {"moduleName": "toolapp", "executable": "toolapp", "executables": {"extra-tool": "#!/bin/sh\necho extra"}}},
        "1.1.0": {"name": "Tool App", "slug": "tool-app", "version": "1.1.0", "dependencies": {"helper-lib": "*"},
                  "boxlang": {"moduleName": "toolapp", "executable": "toolapp"}},
    },
    # A hostile box.json: one launcher name is a path out of the launcher folder.
    "evil": {"1.0.0": {"name": "Evil", "slug": "evil", "version": "1.0.0",
                       "boxlang": {"moduleName": "evil", "executables": {"../../escaped": "echo pwned", "fine": "echo fine"}}}},
    # 1.1.0 is listed but its archive cannot be downloaded.
    "flaky": {"1.0.0": {"name": "Flaky", "slug": "flaky", "version": "1.0.0", "boxlang": {"moduleName": "flaky", "executable": "flaky"}},
              "1.1.0": {"name": "Flaky", "slug": "flaky", "version": "1.1.0", "boxlang": {"moduleName": "flaky", "executable": "flaky"}}},
    "helper-lib": {"2.0.0": {"name": "Helper", "slug": "helper-lib", "version": "2.0.0"}},
}
BROKEN_DOWNLOADS = {("flaky", "1.1.0")}
CONFIG = "class { function main( args ) { println( 'main ' & args.len() ); return 4; } }"


def zip_of(slug, version):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        archive.writestr("box.json", json.dumps(MODULES[slug][version]))
        archive.writestr("ModuleConfig.bx", CONFIG)
    return buffer.getvalue()


def newest(slug):
    return sorted(MODULES[slug], key=lambda v: tuple(int(p) for p in v.split(".")))[-1]


class Handler(http.server.BaseHTTPRequestHandler):
    def reply(self, body, kind="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        parts = [p for p in self.path.split("?")[0].split("/") if p]
        base = "http://127.0.0.1:%d" % self.server.server_port
        if parts[:2] == ["api", "v1"] and parts[2] == "entry" and parts[3] in MODULES:
            slug = parts[3]
            if parts[4:] == ["latest"]:
                version = newest(slug)
                return self.reply({"error": False, "data": {"version": version, "downloadURL": "%s/files/%s-%s.zip" % (base, slug, version)}})
            if parts[4:] == ["versions"]:
                ordered = sorted(MODULES[slug], key=lambda v: tuple(int(p) for p in v.split(".")), reverse=True)
                return self.reply({"error": False, "data": [{"version": v} for v in ordered]})
            if parts[4] == "versions" and parts[5] in MODULES[slug]:
                return self.reply({"error": False, "data": {"downloadURL": "%s/files/%s-%s.zip" % (base, slug, parts[5])}})
        if parts[:3] == ["api", "v1", "install"]:
            return self.reply({"error": False})
        if parts[:1] == ["files"]:
            name = parts[1][:-4]
            slug, _, version = name.rpartition("-")
            if (slug, version) in BROKEN_DOWNLOADS:
                self.send_error(404)
                return
            if slug in MODULES and version in MODULES[slug]:
                return self.reply(zip_of(slug, version), "application/zip")
        self.reply({"error": True, "data": {}, "messages": ["not found"]})

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w") as port_file:
    port_file.write(str(server.server_port))
server.serve_forever()
