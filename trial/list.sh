# Type, mode, size, modification time, link target and path of every output, then its checksum.
find src \( -type f -o -type l \) -not -name '*.csproj' -printf '%y %m %s %Ts [%l] %p\n' | LC_ALL=C sort -k6
find src -type f -not -name '*.csproj' -print0 | LC_ALL=C sort -z | xargs -0r sha256sum
