resource "cloudflare_pages_project" "martin_bruzina_cz" {
  account_id        = var.account_id
  name              = "martin-bruzina-cz"
  production_branch = "main"
}

resource "cloudflare_pages_domain" "martin_bruzina_cz" {
  account_id   = var.account_id
  project_name = cloudflare_pages_project.martin_bruzina_cz.name
  name         = "martin.bruzina.cz"
}

resource "cloudflare_pages_project" "bruzit_com" {
  account_id        = var.account_id
  name              = "bruzit-com"
  production_branch = "main"
}

resource "cloudflare_pages_domain" "bruzit_com" {
  account_id   = var.account_id
  project_name = cloudflare_pages_project.bruzit_com.name
  name         = "www.bruzit.com"
}
