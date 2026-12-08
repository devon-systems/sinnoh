# aly.gg is the canonical host for the aly.codes site; see k8s/ingress/aly-codes.yaml.

# Adopt the registrar's parking records and repoint them at sunnyshore.
import {
  to = cloudflare_dns_record.aly_gg_apex_a
  id = "${local.zones.aly_gg}/59fc3c27bdbfa83c3549311f2e420e84"
}

import {
  to = cloudflare_dns_record.aly_gg_www_cname
  id = "${local.zones.aly_gg}/7da12e95aae29236350749e7f4018454"
}

resource "cloudflare_dns_record" "aly_gg_apex_a" {
  zone_id  = local.zones.aly_gg
  name     = "aly.gg"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_gg_www_cname" {
  zone_id  = local.zones.aly_gg
  name     = "www.aly.gg"
  type     = "CNAME"
  content  = "aly.gg"
  proxied  = true
  ttl      = 1
  tags     = []
  settings = { flatten_cname = false }
}

resource "cloudflare_dns_record" "aly_gg_atproto_txt" {
  zone_id  = local.zones.aly_gg
  name     = "_atproto.aly.gg"
  type     = "TXT"
  content  = "\"did=did:plc:zntngpowgd6rorjt3haywj36\""
  proxied  = false
  ttl      = 1
  tags     = []
  settings = {}
}
