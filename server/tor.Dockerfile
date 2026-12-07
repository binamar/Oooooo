FROM alpine:3.20

RUN apk add --no-cache tor curl && \
    mkdir -p /var/lib/tor && \
    chown -R tor:tor /var/lib/tor

RUN printf "SocksPort 0.0.0.0:9050\nDataDirectory /var/lib/tor\nLog notice stdout\n" > /etc/tor/torrc

USER tor
EXPOSE 9050
CMD ["tor", "-f", "/etc/tor/torrc"]
