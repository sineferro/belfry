"""Answers GET from a tree of published answers, over TLS: serve.py TREE CERT KEY PORT [LEFT_OUT...]

The tree has an index.json or index.xml in a directory for each path, as DMTF's Redfish-Mockup-Creator makes it. What begins with
a LEFT_OUT is not answered. It says nothing of its own that could pass for the BMC's: no Server header, and errors in the form of
tyto's own baseline."""
import http.server
import json
import os
import ssl
import sys

tree, cert, key, port, left_out = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), tuple(sys.argv[5:])
MISSING = (b'{"error":{"code":"Base.1.20.ResourceMissingAtURI","message":"The resource at the URI was not found.",'
           b'"@Message.ExtendedInfo":[{"MessageId":"Base.1.20.ResourceMissingAtURI"}]}}')
# A tree has no statuses. These are what the registry of the messages gives for two errors, and any other answer is given as 200
STATUS = {"ResourceNotFound": 404, "InternalError": 500}


def status(body):
    """The status of an answer, which an error's message tells"""
    code = json.loads(body).get("error", {}).get("code", "")
    return STATUS.get(code.rsplit(".", 1)[-1], 200)


def size(path, following):
    """How many members the page at path has, by the number that the next one begins at"""
    begins = [int(at.split("$skip=")[1]) if "$skip=" in at else 0 for at in (path, following)]
    return begins[1] - begins[0]


def page(path, body):
    """A page of a long collection as the BMC gave it. The tool that made the dump put the members of all later pages in, too"""
    read = json.loads(body)
    if not read.get("Members@odata.nextLink"):
        return body
    read["Members"] = read["Members"][:size(path, read["Members@odata.nextLink"])]
    return json.dumps(read, indent=4).encode()


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        # a page of a long collection has its query in the name of its directory
        path = self.path.strip("/")
        for name, kind in ("index.json", "application/json"), ("index.xml", "application/xml"):
            file = os.path.join(tree, path, name)
            if ".." not in path and not path.startswith(left_out) and os.path.isfile(file):
                with open(file, "rb") as f:
                    body = f.read()
                if kind == "application/json":
                    return self.answer(status(body), kind, page(path, body))
                return self.answer(200, kind, body)
        return self.answer(404, "application/json", MISSING)

    def answer(self, status, kind, body):
        self.send_response_only(status)
        self.send_header("Date", self.date_time_string())
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("OData-Version", "4.0")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True


Handler.wbufsize = -1  # the headers and the body go in one write, as a client would wait for the second of two
server = Server(("127.0.0.1", port), Handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
