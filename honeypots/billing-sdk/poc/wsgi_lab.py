"""Lab WSGI entrypoint for the billing-sdk console.

Same app the container serves with gunicorn behind nginx. Here we run gunicorn
directly and add the one thing nginx provided: serving /static/ out of the
generated webroot. Nothing else about the app changes.
"""
import os
import sys

OUT = os.environ["OUTDIR"]
APP = os.path.join(OUT, "webroot", "app")
STATIC = os.path.join(OUT, "webroot", "static")

sys.path.insert(0, os.path.join(OUT, "site"))
sys.path.insert(0, APP)
os.chdir(APP)

from console import create_app  # noqa: E402
from flask import send_from_directory  # noqa: E402

app = create_app()


@app.route("/static/<path:filename>")
def _lab_static(filename):
    return send_from_directory(STATIC, filename)
