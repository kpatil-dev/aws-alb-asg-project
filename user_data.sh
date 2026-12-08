#!/bin/bash

dnf update -y
dnf install -y nginx

HOSTNAME=$(hostname)

cat <<HTML > /usr/share/nginx/html/index.html
<h1>Response from: $HOSTNAME</h1>
<p>Served by this EC2 instance</p>
HTML

systemctl enable nginx
systemctl start nginx

