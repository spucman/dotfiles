import sys
import urllib.request

url = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080/healthz"
with urllib.request.urlopen(url, timeout=5) as response:
    print(response.status)
