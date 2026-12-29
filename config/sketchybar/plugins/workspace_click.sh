#!/usr/bin/env bash
if pgrep -ax rift >/dev/null; then /opt/homebrew/bin/rift-cli execute workspace switch $(($1 - 1))
else /opt/homebrew/bin/aerospace workspace "$1" </dev/null; fi
