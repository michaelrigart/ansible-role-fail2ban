ARG BASE
FROM $BASE
RUN apt-get update \
  && apt-get install --yes --no-install-recommends systemd systemd-sysv dbus python3 python3-apt
CMD ["/lib/systemd/systemd"]
