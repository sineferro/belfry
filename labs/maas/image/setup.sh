#!/bin/sh
# At the first start, before MAAS's own services: its database, and its first user, `lab`
set -eu
maas-region local_config_set --maas-url "$MAAS_URL" --database-host "$DATABASE_HOST" --database-port 5432 \
  --database-name maas --database-user maas --database-pass "$DATABASE_PASSWORD"
maas-rack config --region-url "$MAAS_URL"
maas-region dbupgrade
maas-region createadmin --username lab --password example-password-1 --email lab@example.com
maas-region apikey --username lab > /var/lib/maas/apikey
touch /var/lib/maas/ready
