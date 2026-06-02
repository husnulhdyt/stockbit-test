FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1
ENV PORT=8080

WORKDIR /app

COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY api ./api
COPY docs ./docs
COPY scripts ./scripts
COPY sql ./sql
COPY warehouse ./warehouse
COPY source_data/ERD.png ./source_data/ERD.png
COPY index.html details.html readme.html README.md ./

EXPOSE 8080

CMD ["sh", "-c", "python api/main.py --host 0.0.0.0 --port ${PORT:-8080}"]
