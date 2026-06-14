# Alias the subdomain to the internet-facing ALB
resource "aws_route53_record" "app" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = local.fqdn
  type    = "A"

  alias {
    name                   = aws_lb.web_external.dns_name
    zone_id                = aws_lb.web_external.zone_id
    evaluate_target_health = true
  }
}
