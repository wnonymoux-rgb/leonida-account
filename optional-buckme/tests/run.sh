#!/bin/sh
# All offline tests. Needs g++, g++-mingw-w64-x86-64-posix and wine64.
cd "$(dirname "$0")/.." || exit 1
bad=0
g++ -std=c++20 -g -O1 -Wall -Wextra -Wno-misleading-indentation -fsanitize=address,undefined tests/core_test.cpp -o build/core_test && build/core_test || bad=1
x86_64-w64-mingw32-g++-posix -std=c++20 -O1 -municode -isystem sdk -Wno-cast-function-type -static tests/host_test.cpp -o build/host_test.exe || exit 1
out=$(mktemp -d)
env -i HOME="$HOME" PATH=/usr/bin:/bin WINEPREFIX="${WINEPREFIX:-/tmp/wp}" WINEDEBUG=-all "${WINE:-/usr/lib/wine/wine64}" cmd /c exit >/dev/null 2>&1 # wine sets itself up once, before the rest start together
for s in ${*:-main cut split place odd othermod pocketmod limits auto off early keep build nohook native smaller tiny}; do
  env -i HOME="$HOME" PATH=/usr/bin:/bin WINEPREFIX="${WINEPREFIX:-/tmp/wp}" WINEDEBUG=-all timeout 110 \
    "${WINE:-/usr/lib/wine/wine64}" build/host_test.exe build/LeonidaBuckMeLimit.asi "Z:$out/$s" "$s" >"$out/$s.txt" 2>&1 || echo "exit $s: $?" >>"$out/$s.txt" &
done
wait
for f in "$out"/*.txt; do cat "$f"; grep -q ' 0 failed' "$f" && ! grep -q '^exit' "$f" || bad=1; done
[ $bad = 0 ] && echo "ALL OK" || echo "SOMETHING FAILED"
exit $bad
