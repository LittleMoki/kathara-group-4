#!/bin/bash
# Builds the three lab images on top of the course images. Run once (from WSL or Git Bash).
set -e
cd "$(dirname "$0")/images"
DOCKER=${DOCKER:-docker}; command -v $DOCKER >/dev/null || DOCKER=docker.exe
$DOCKER build -t g4/node   node
$DOCKER build -t g4/ips    ips
$DOCKER build -t g4/dalodb dalodb
$DOCKER images | grep '^g4/'
