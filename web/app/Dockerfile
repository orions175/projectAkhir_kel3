FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
COPY templates/ ./templates/
COPY static/ ./static/
RUN useradd -r -m -s /usr/sbin/nologin appuser
ENV HOME=/home/appuser
USER appuser
CMD ["gunicorn", "-b", "127.0.0.1:8000", "app:app"]
