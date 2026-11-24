# Three stages (distroless pattern of ADR-0050, see ADR-0051):
#
#   build    compiles, runs the tests and assembles the release and the root
#            filesystem of the runtime image.
#   debug    the build stage as a runnable image, with a shell and the
#            Alpine tools. Tagged <version>-debug; for `kubectl debug` or as
#            a temporary replacement of the runtime image.
#   runtime  (default, last stage) FROM scratch: the release and its shared
#            libraries. No shell, no package manager.
#
# The ENV defaults are set in the build stage (inherited by debug) and again
# in the runtime stage (a scratch stage inherits nothing). Keep them in step.

FROM erlang:26-alpine AS build

WORKDIR /app
COPY . .

RUN apk add --no-cache bash git build-base wget lksctp-tools \
  && adduser -D -u 1000 aaa-user \
  && wget -qO- https://github.com/erlang/rebar3/releases/download/3.23.0/rebar3 \
       | install -m 0755 /dev/stdin /usr/local/bin/rebar3 \
  && rebar3 clean \
  && rebar3 test \
  && rebar3 as prod release \
  && mkdir -p /data && chown aaa-user:aaa-user /data

RUN ./scripts/make-rootfs.sh /app/_build/prod/rel/aaa_server "$(head -1 VERSION)" /rootfs 1000

# Diameter identity
ENV AAA_ORIGIN_REALM="mnc001.mcc001.3gppnetwork.org"
# SWm server (ePDG connects here)
ENV AAA_SWM_PORT="3868"
ENV AAA_SWM_TRANSPORT="tcp"
# SWx client (toward HSS via DRA)
ENV DRA_HOST="dra-diameter"
ENV DRA_PORT="3868"
ENV DRA_TRANSPORT="tcp"
# S6b server (PGW connects here)
ENV AAA_S6B_PORT="3869"
ENV AAA_S6B_TRANSPORT="tcp"
# PLMN
ENV MCC="001"
ENV MNC="01"
# HTTP API
ENV AAA_API_PORT="8080"


# ---------------------------------------------------------------------------
FROM build AS debug

EXPOSE 3868 3869 8080

USER aaa-user

# The relx start script: a distributed node, so `bin/aaa_server remote_console`
# and `bin/aaa_server eval` work in this image only.
CMD ["/app/_build/prod/rel/aaa_server/bin/aaa_server", "foreground"]


# ---------------------------------------------------------------------------
FROM scratch AS runtime

COPY --from=build /rootfs /

# Same defaults as the build stage above.
ENV AAA_ORIGIN_REALM="mnc001.mcc001.3gppnetwork.org" \
    AAA_SWM_PORT="3868" \
    AAA_SWM_TRANSPORT="tcp" \
    DRA_HOST="dra-diameter" \
    DRA_PORT="3868" \
    DRA_TRANSPORT="tcp" \
    AAA_S6B_PORT="3869" \
    AAA_S6B_TRANSPORT="tcp" \
    MCC="001" \
    MNC="01" \
    AAA_API_PORT="8080"

# What the relx start script would export before it execs erlexec.
ENV ROOTDIR="/opt/aaa_server" \
    BINDIR="/opt/aaa_server/erts/bin" \
    EMU="beam" \
    PROGNAME="erl" \
    ERL_INETRC="/etc/erl_inetrc" \
    ERL_CRASH_DUMP="/tmp/erl_crash.dump"

WORKDIR /opt/aaa_server

EXPOSE 3868 3869 8080

USER 1000:1000

# erlexec directly, with the arguments of `bin/aaa_server foreground`. Not taken
# over from the generated vm.args: the node name and the cookie. A
# distributed node needs epmd, which erlexec starts through /bin/sh, and
# nothing here uses Erlang distribution.
ENTRYPOINT ["/opt/aaa_server/erts/bin/erlexec", "-noinput", "+Bd", \
            "+C", "multi_time_warp", \
            "-boot", "/opt/aaa_server/releases/current/start", "-mode", "embedded", \
            "-boot_var", "SYSTEM_LIB_DIR", "/opt/aaa_server/lib", \
            "-config", "/opt/aaa_server/releases/current/sys.config"]
