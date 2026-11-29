resource "cloudflare_dns_record" "aly_town_apex_a" {
  zone_id  = local.zones.aly_town
  name     = "aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_www_cname" {
  zone_id  = local.zones.aly_town
  name     = "www.aly.town"
  type     = "CNAME"
  content  = "aly.town"
  proxied  = true
  ttl      = 1
  tags     = []
  settings = { flatten_cname = false }
}

resource "cloudflare_dns_record" "aly_town_skytrace_a" {
  zone_id  = local.zones.aly_town
  name     = "skytrace.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_bobbin_a" {
  zone_id  = local.zones.aly_town
  name     = "bobbin.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_slingshot_a" {
  zone_id  = local.zones.aly_town
  name     = "slingshot.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_atbbs_a" {
  zone_id  = local.zones.aly_town
  name     = "atbbs.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_skytrace_atproto_txt" {
  zone_id  = local.zones.aly_town
  name     = "_atproto.skytrace.aly.town"
  type     = "TXT"
  content  = "\"did=did:plc:jwxdvd2mdtdq7la7toiy2rjc\""
  proxied  = false
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_petal_a" {
  zone_id  = local.zones.aly_town
  name     = "petal.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_albedo_a" {
  zone_id  = local.zones.aly_town
  name     = "albedo.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}

resource "cloudflare_dns_record" "aly_town_labelview_a" {
  zone_id  = local.zones.aly_town
  name     = "labelview.aly.town"
  type     = "A"
  content  = local.sunnyshore
  proxied  = true
  ttl      = 1
  tags     = []
  settings = {}
}
