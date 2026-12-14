# Ansible control node image (also used for --lint and CI).
# Ansible 13+ needs Python >= 3.12.
FROM python:3.15-slim

ENV LC_ALL=C.UTF-8 \
    LANG=C.UTF-8 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_ROOT_USER_ACTION=ignore \
    PYTHONWARNINGS="ignore:DSA is deprecated" \
    ANSIBLE_COLLECTIONS_PATH=/usr/share/ansible/collections

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-client git rsync \
 && rm -rf /var/lib/apt/lists/*

COPY requirements.txt requirements.yml /tmp/
RUN pip install -r /tmp/requirements.txt \
 && ansible-galaxy collection install -r /tmp/requirements.yml -p "$ANSIBLE_COLLECTIONS_PATH"

WORKDIR /work
ENV ANSIBLE_CONFIG=/work/ansible.cfg
