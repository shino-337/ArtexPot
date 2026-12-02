FROM python:3.12-slim

WORKDIR /srv/www
# Served as /.git so that `git-dumper <url>/.git` finds a plain .git tree.
COPY unclonable.git .git

EXPOSE 8080
CMD ["python3", "-m", "http.server", "8080", "--bind", "0.0.0.0"]
