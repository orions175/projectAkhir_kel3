FROM python:3.12-slim

WORKDIR /app

COPY --chmod=644 requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY --chmod=644 app.py auth.py admin.py database.py manage.py ./
COPY templates/ ./templates/
COPY static/ ./static/

RUN find /app/templates /app/static -type d -exec chmod 755 {} + \
    && find /app/templates /app/static -type f -exec chmod 644 {} + \
    && useradd -r -m -s /usr/sbin/nologin appuser

ENV HOME=/home/appuser

USER appuser

CMD ["gunicorn", "-b", "127.0.0.1:8000", "app:app"]
