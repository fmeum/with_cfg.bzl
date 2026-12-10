#!/usr/bin/env bash

if [[ "$TEST_TIMEOUT" != 17 ]]; then
  echo "Expected TEST_TIMEOUT=17, got $TEST_TIMEOUT" >&2
  exit 1
fi
