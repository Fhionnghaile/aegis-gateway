# Detections topic -> responder: rpk reads each detection and pipes it, one JSON line at a time,
# into the responder's -stdin mode (README: "rpk topic consume detections -f '%v\n' | responder -stdin").
FROM golang:1.27 AS build
WORKDIR /src
COPY . .
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /responder ./cmd/responder

FROM redpandadata/redpanda:v24.2.7
COPY --from=build /responder /usr/local/bin/responder
ENTRYPOINT ["/bin/bash", "-c", "until rpk topic describe detections -X brokers=redpanda:9092 >/dev/null 2>&1; do sleep 1; done; rpk topic consume detections -X brokers=redpanda:9092 -o start -f '%v\\n' | responder -stdin"]
