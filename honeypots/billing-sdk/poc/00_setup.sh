#!/bin/sh
# 00: one-time setup - copy/normalise sources, get Python 3.14 headers rootlessly,
#     create the console venv. Re-runnable. Needs: gcc, make, openssl, git-less apt.
set -eu
cd "$(dirname "$0")"
. ./lab.env

echo "== 00.0 directories =="
mkdir -p "$LAB/logs" "$LAB/work/state" "$LAB/work/link" "$LAB/work/out" "$LAB/work/hpconf" "$LAB/work/hplogs"

echo "== 00.1 sources =="
python3 prepare_sources.py

echo "== 00.2 python headers + python3-config shim =="
SYSINC=$(python3 -c 'import sysconfig;print(sysconfig.get_path("include"))')
if [ -f "$SYSINC/Python.h" ]; then
	echo "   system headers present at $SYSINC"
	SYSROOT_INC="$(dirname "$SYSINC")"
	echo "-I$SYSINC -I$SYSROOT_INC" > "$LAB/build/includes.txt"
else
	if [ ! -f "$LAB/build/hdr/usr/include/python3.14/Python.h" ]; then
		mkdir -p "$LAB/build"
		( cd "$LAB/build" && apt-get download python3.14-dev libpython3.14-dev )
		( cd "$LAB/build" && for d in *.deb; do dpkg-deb -x "$d" hdr; done )
	fi
	echo "-I$LAB/build/hdr/usr/include/python3.14 -I$LAB/build/hdr/usr/include/x86_64-linux-gnu/python3.14 -I$LAB/build/hdr/usr/include" > "$LAB/build/includes.txt"
fi
mkdir -p "$LAB/build/bin"
cat > "$LAB/build/bin/python3-config" <<EOF
#!/bin/sh
case "\$1" in
--includes | --cflags) cat "$LAB/build/includes.txt" ;;
*) exec "$LAB/build/hdr/usr/bin/python3.14-config" "\$@" 2>/dev/null || echo "" ;;
esac
EOF
chmod +x "$LAB/build/bin/python3-config"

echo "== 00.3 console venv (flask + gunicorn) =="
if [ ! -x "$LAB/venv-console/bin/gunicorn" ]; then
	python3 -m venv "$LAB/venv-console"
	"$LAB/venv-console/bin/pip" -q install --upgrade pip
	"$LAB/venv-console/bin/pip" -q install flask==3.0.3 gunicorn==22.0.0
fi
"$LAB/venv-console/bin/python" -c 'import flask, gunicorn; print("   flask", flask.__version__)'

echo "00: ready"
