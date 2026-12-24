ARG IMAGE
FROM ${IMAGE}

RUN apt-get update \
    && apt-get install --yes --no-install-recommends dbus python3 sudo systemd systemd-sysv \
    && rm -rf /var/lib/apt/lists/* /usr/sbin/policy-rc.d \
    && useradd --create-home --shell /bin/bash ansible \
    && echo 'ansible ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/ansible

CMD ["/sbin/init"]
