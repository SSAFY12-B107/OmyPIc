# syntax=docker/dockerfile:1
# Build local audio codecs only, without network protocols or XML/TLS libraries.
FROM debian:trixie-slim AS audio
WORKDIR /build
RUN sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources \
 && apt-get update && apt-get install -y --no-install-recommends build-essential libmp3lame-dev xz-utils nasm \
 && apt-get source ffmpeg && cd ffmpeg-*/ \
 && ./configure --disable-autodetect --disable-network --disable-doc --disable-debug \
      --disable-everything --disable-ffplay --enable-libmp3lame --enable-protocol=file,pipe,cache \
      --enable-demuxer=mp3,wav,mov,ogg,matroska,aac,flac --enable-muxer=mp3,wav \
      --enable-parser=mpegaudio,aac,opus,flac --enable-decoder=mp3,mp3float,pcm_s16le,pcm_s24le,pcm_f32le,aac,opus,vorbis,flac \
      --enable-encoder=libmp3lame,pcm_s16le --enable-filter=aresample,aformat,anull \
 && make -j4 ffmpeg ffprobe && install -m755 ffmpeg ffprobe /usr/local/bin/

FROM python:3.11-slim-trixie AS dependencies
RUN python -m venv /opt/venv && /opt/venv/bin/pip install -U pip setuptools wheel
COPY requirements-runtime.txt /tmp/
RUN --mount=type=cache,target=/root/.cache/pip /opt/venv/bin/pip install -r /tmp/requirements-runtime.txt
# Validate dependencies before removing build-only tooling from the runtime venv.
RUN /opt/venv/bin/pip check && /opt/venv/bin/python -m pip uninstall -y setuptools wheel pip

FROM python:3.11-slim-trixie
COPY --from=audio /usr/local/bin/ff* /usr/local/bin/
ENV PATH="/opt/venv/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends libmp3lame0 \
    && /usr/local/bin/python -m pip uninstall -y setuptools wheel pip \
    && rm -rf /usr/local/lib/python3.11/ensurepip \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --create-home app
COPY --from=dependencies /opt/venv /opt/venv
WORKDIR /app
COPY --chown=app:app . .
USER app
EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
