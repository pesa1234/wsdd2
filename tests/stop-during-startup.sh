#!/bin/sh
# Check that wsdd2 exits when a stop signal arrives while it is starting,
# before it waits for traffic, even when SIGHUP follows the stop signal.
#
# A preloaded getifaddrs() sends the signals from inside the interface scan.
# wsdd2 runs LLMNR only, on lo, so no packet of its own ends the wait.
# Use a build without sanitizers: ASan must be the first library loaded.
#
# Usage: tests/stop-during-startup.sh ./wsdd2

set -eu

wsdd2=${1:?usage: $0 ./wsdd2}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/stop.c" <<'C'
#define _GNU_SOURCE
#include <dlfcn.h>
#include <signal.h>

struct ifaddrs;

int getifaddrs(struct ifaddrs **list)
{
	int (*next)(struct ifaddrs **);

	*(void **)&next = dlsym(RTLD_NEXT, "getifaddrs");
	raise(SIGTERM);
	raise(SIGHUP);
	return next(list);
}
C
${CC:-cc} -shared -fPIC -o "$tmp/stop.so" "$tmp/stop.c" -ldl

rc=0
timeout -s KILL 10 env LD_PRELOAD="$tmp/stop.so" "$wsdd2" -l -i lo || rc=$?
if [ "$rc" -ne 0 ]; then
	echo "FAIL  stop signal during startup: exit status $rc (want 0)" >&2
	exit 1
fi
echo "ok    stop signal during startup"
