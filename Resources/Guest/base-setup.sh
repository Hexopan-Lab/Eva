#!/bin/sh
# Builds Eva's computer (Debian, arm64). Runs once, as root, inside a temporary VM with
# internet access; Eva's computer is cloned from the result.
#
# Kept small: everyday tools Eva uses for its work (Python, curl, git…) plus the firewall's
# needs. Anything else can be installed from the terminal in developer mode.
set -eu
export DEBIAN_FRONTEND=noninteractive

echo "==> Installing packages"
apt-get -o Acquire::Languages=none update
apt-get install -y --no-install-recommends \
  ca-certificates curl wget git \
  iptables iproute2 procps util-linux \
  less nano vim jq unzip zip xz-utils file \
  python3 python3-pip python3-venv \
  busybox-static

# Eva's firewall runs this static busybox from a read-only copy of this computer.
test -x /usr/bin/busybox || { echo "busybox-static is missing"; exit 1; }

echo "==> Creating the user eva"
if ! id eva >/dev/null 2>&1; then
  useradd --create-home --uid 1000 --user-group --shell /bin/bash eva
fi
install -d -o eva -g eva -m 0755 /home/eva/files /home/eva/.local /home/eva/.local/bin
cat > /home/eva/.bashrc <<'RC'
export PATH="$HOME/.local/bin:$PATH"
export PIP_BREAK_SYSTEM_PACKAGES=1
PS1='\u@\h:\w\$ '
RC
chown eva:eva /home/eva/.bashrc
mkdir -p /etc/pip && printf '[global]\nbreak-system-packages = true\n' > /etc/pip.conf

# eva-fetch: a web page as readable text, for Eva's fetch_web_page tool.
cat > /usr/local/bin/eva-fetch <<'PY'
#!/usr/bin/env python3
import html, re, sys, urllib.request
from html.parser import HTMLParser

class Text(HTMLParser):
    skip = {"script", "style", "noscript", "svg", "head", "nav", "footer"}
    def __init__(self):
        super().__init__()
        self.parts, self.depth, self.title, self.in_title = [], 0, "", False
    def handle_starttag(self, tag, attrs):
        if tag in self.skip: self.depth += 1
        if tag == "title": self.in_title = True
        if tag in ("p", "br", "li", "h1", "h2", "h3", "h4", "tr", "div"): self.parts.append("\n")
    def handle_endtag(self, tag):
        if tag in self.skip and self.depth: self.depth -= 1
        if tag == "title": self.in_title = False
    def handle_data(self, data):
        if self.in_title: self.title += data
        elif not self.depth: self.parts.append(data)

url = sys.argv[1]
request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (Eva assistant)"})
with urllib.request.urlopen(request, timeout=20) as response:
    kind = response.headers.get("Content-Type", "")
    body = response.read(3_000_000).decode(response.headers.get_content_charset() or "utf-8", "replace")
if "html" not in kind:
    print(body[:20000]); sys.exit(0)
parser = Text(); parser.feed(body)
text = html.unescape("".join(parser.parts))
text = re.sub(r"[ \t]+", " ", text)
text = re.sub(r"\n\s*\n+", "\n\n", text).strip()
print(parser.title.strip()); print(); print(text[:20000])
PY
chmod 755 /usr/local/bin/eva-fetch

install -d -m 0755 /run/eva
echo "eva-computer-1" > /etc/eva-base-version

echo "==> Cleaning up"
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*.deb /tmp/* /root/.cache /home/eva/.cache
echo "==> Eva's computer is ready"
