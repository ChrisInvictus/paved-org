"""The whole demo in one page: print who IAP says you are.

IAP authenticates every request at the load balancer and asserts the
verified identity to the backend via headers. If this page shows your
email, the zero-trust chain held end to end: no VPN, no shared secret,
no anonymous ingress -- identity or nothing.
"""

import os

from flask import Flask, request

app = Flask(__name__)


@app.route("/")
def whoami():
    email = request.headers.get("X-Goog-Authenticated-User-Email", "(no IAP header -- did you bypass the front door?)")
    user_id = request.headers.get("X-Goog-Authenticated-User-Id", "(none)")
    return (
        "<h1>paved-org / iap-demo</h1>"
        f"<p>IAP-asserted identity: <b>{email}</b></p>"
        f"<p>Subject: {user_id}</p>"
        "<p>Every request to this page was identity-checked at the edge. "
        "No VPN. No public ingress. That is the whole demo.</p>"
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
