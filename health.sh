#!/usr/bin/env bash
set -eu
date -u
yc alb load-balancer target-states hw4-alb --format json --target-group-name hw4-targets --backend-group-name hw4-backends
