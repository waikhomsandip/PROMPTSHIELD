FROM eclipse-temurin:11-jdk-jammy

ENV DEBIAN_FRONTEND=noninteractive
ENV PYTHONUNBUFFERED=1

RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Python ONNX AI service dependencies
COPY ai_service/requirements.txt ./ai_service/requirements.txt
RUN pip3 install --no-cache-dir -r ai_service/requirements.txt

# Copy source code and compile Java 11 backend
COPY src ./src
COPY ai_service/server.py ./ai_service/server.py
COPY entrypoint.sh ./entrypoint.sh

RUN mkdir -p out && find src -name "*.java" > sources.txt && javac -encoding UTF-8 -d out @sources.txt && rm sources.txt
RUN chmod +x entrypoint.sh

EXPOSE 8080

CMD ["./entrypoint.sh"]
