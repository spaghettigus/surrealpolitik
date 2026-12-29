# Build from the repository root: docker build -f Server/Dockerfile .

FROM swift:6.4.4-noble AS build
WORKDIR /build

COPY Packages/GameCore Packages/GameCore
COPY Packages/GameWire Packages/GameWire
COPY Server/Package.swift Server/Package.resolved Server/
COPY Server/Sources Server/Sources
# The manifest declares a test target, which SwiftPM wants a source file for. The tests stay out of
# the image, and `--product Run` never compiles this one.
RUN mkdir -p Server/Tests/AppTests && touch Server/Tests/AppTests/Placeholder.swift

# The Swift standard library is linked in, so the runtime stage needs no Swift libraries.
RUN swift build -c release --package-path Server --product Run \
      --static-swift-stdlib --force-resolved-versions \
  && mkdir /app \
  && cp "$(swift build -c release --package-path Server --static-swift-stdlib --show-bin-path)/Run" /app/Run

# Fails the build if the debug sign-in route was compiled in. The first count proves that `strings`
# can see the binary's literals, so a zero in the second means something.
RUN test "$(strings /app/Run | grep -c 'surrealpolitik_room' || true)" -ge 1 \
  && test "$(strings /app/Run | grep -c 'test-signin-local' || true)" -eq 0

FROM ubuntu:noble AS runtime

# `ldd /app/Run` names only glibc, libstdc++, libgcc_s and libz, which the base image has.
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates tzdata \
  && rm -rf /var/lib/apt/lists/* \
  && useradd --system --user-group --no-create-home surrealpolitik

WORKDIR /app
COPY --from=build /app/Run /app/Run
USER surrealpolitik

EXPOSE 8080
ENTRYPOINT ["/app/Run"]
CMD ["serve", "--env", "production", "--hostname", "0.0.0.0", "--port", "8080"]
