servers = {}

zones = {
  "bruzit.com" = {
    "@ CAA"      = ["0 issue \"pki.goog; cansignhttpexchanges=yes\"", "0 issue \"letsencrypt.org\"", "0 issue \"ssl.com\"", "0 issue \"sectigo.com\"", "0 issuewild \";\""]
    "@ MX"       = ["0 ."]
    "@ TXT"      = ["\"v=spf1 -all\""]
    "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
    "www CNAME"  = ["bruzit-com.pages.dev."]
  }
  "bruzina.cz" = {
    "@ A"                              = ["168.119.167.224"]
    "@ AAAA"                           = ["2a01:4f8:c2c:d68f::1"]
    "@ MX"                             = ["1 wes1-mx1.wedos.net.", "1 wes1-mx2.wedos.net.", "10 wes1-mx-backup.wedos.net."]
    "@ TXT"                            = ["\"v=spf1 mx a include:_spf.we.wedos.net include:_spf.vedos.email -all\""]
    "_dmarc TXT"                       = ["\"v=DMARC1; p=none; rua=mailto:martin@bruzina.cz\""]
    "martin CNAME"                     = ["martin-bruzina-cz.pages.dev."]
    "ftp CNAME"                        = ["174451.w51.wedos.net."]
    "imap CNAME"                       = ["wes1-imap.wedos.net."]
    "pop3 CNAME"                       = ["wes1-imap.wedos.net."]
    "smtp CNAME"                       = ["wes1-smtp.wedos.net."]
    "key1.wedos-dkim._domainkey CNAME" = ["key1.dkim-we.wedos.net."]
    "key2.wedos-dkim._domainkey CNAME" = ["key2.dkim-we.wedos.net."]
    "p01._domainkey CNAME"             = ["p01._domainkey.vedos.email."]
  }
  "bruzina.com" = {
    "@ MX"       = ["0 ."]
    "@ TXT"      = ["\"v=spf1 -all\""]
    "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
  }
  "bruzinovi.cz" = {}
  "bruzit.cz" = {
    "@ MX"       = ["0 ."]
    "@ TXT"      = ["\"v=spf1 -all\""]
    "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
  }
  "cronobot.com" = {
    "@ MX"       = ["0 ."]
    "@ TXT"      = ["\"v=spf1 -all\""]
    "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
  }
  "xebis.com" = {
    "@ MX"       = ["0 ."]
    "@ TXT"      = ["\"v=spf1 -all\""]
    "_dmarc TXT" = ["\"v=DMARC1; p=reject\""]
  }
}
