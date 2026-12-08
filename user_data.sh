#!/bin/bash

dnf update -y
dnf install -y nginx

systemctl enable amazon-ssm-agent
systemctl start amazon-ssm-agent

HOSTNAME=$(hostname)

cat <<HTML > /usr/share/nginx/html/index.html
<h1>Response from: $HOSTNAME</h1>
<p>Served by this EC2 instance</p>
HTML

systemctl enable nginx
systemctl start nginx


