FROM python:3.12-alpine AS build
COPY requirements.txt /tmp/
RUN pip install --no-cache-dir --no-compile --target=/deps -r /tmp/requirements.txt
FROM python:3.12-alpine
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=/deps
WORKDIR /srv
COPY --from=build /deps /deps
COPY app.py index.html ./
USER 10001:10001
HEALTHCHECK --interval=10s --timeout=4s --retries=5 CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8000/health',timeout=3)"
CMD ["python","-m","gunicorn","--threads","4","--bind","0.0.0.0:8000","app:app"]
