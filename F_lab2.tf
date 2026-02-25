# Explanation: jalen only opens the hangar to CloudFront — everyone else gets the Wookiee roar.
data "aws_ec2_managed_prefix_list" "jalen_cf_origin_facing01" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}


# Explanation: Only CloudFront origin-facing IPs may speak to the ALB — direct-to-ALB attacks die here.
resource "aws_security_group_rule" "jalen_alb_ingress_cf44301" {
  type              = "ingress"
  security_group_id = aws_security_group.jalen_alb_sg01.id
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"

  prefix_list_ids = [
    data.aws_ec2_managed_prefix_list.jalen_cf_origin_facing01.id
  ]
}



# Explanation: This is jalen’s secret handshake — if the header isn’t present, you don’t get in.
resource "random_password" "jalen_origin_header_value01" {
  length  = 32
  special = false
}



# Explanation: ALB checks for jalen’s secret growl — no growl, no service.
resource "aws_lb_listener_rule" "jalen_require_origin_header01" {
  listener_arn = aws_lb_listener.jalen_https_listener01.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.jalen_tg01.arn
  }

  condition {
    http_header {
      http_header_name = "X-jalen-Growl"
      values           = [random_password.jalen_origin_header_value01.result]
    }
  }
}

# Explanation: If you don’t know the growl, you get a 403 — jalen does not negotiate.
resource "aws_lb_listener_rule" "jalen_default_block01" {
  listener_arn = aws_lb_listener.jalen_https_listener01.arn
  priority     = 99

  action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Forbidden"
      status_code  = "403"
    }
  }

  condition {
    path_pattern { values = ["*"] }
  }
}


#########################################################################################################

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

# Explanation: The shield generator moves to the edge — CloudFront WAF blocks nonsense before it hits your VPC.
resource "aws_wafv2_web_acl" "jalen_cf_waf01" {
  provider = aws.us_east_1
  name  = "${var.project_name}-cf-waf01"
  scope = "CLOUDFRONT"

  default_action { 
    allow {} 
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.project_name}-cf-waf01"
    sampled_requests_enabled   = true
  }

  rule {
    name     = "AWSManagedRulesCommonRuleSet"
    priority = 1
    override_action { 
        none {} 
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.project_name}-cf-waf-common"
      sampled_requests_enabled   = true
    }
  }
}



#########################################################################################################

data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewer"
}


# Explanation: CloudFront is the only public doorway — jalen stands behind it with private infrastructure.
resource "aws_cloudfront_distribution" "jalen_cf01" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "${var.project_name}-cf01"

  origin {
    origin_id   = "${var.project_name}-alb-origin01"
    domain_name = aws_lb.jalen_alb01.dns_name

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }

    # Explanation: CloudFront whispers the secret growl — the ALB only trusts this.
    custom_header {
      name  = "X-jalen-Growl"
      value = random_password.jalen_origin_header_value01.result
    }
  }

  default_cache_behavior {
    target_origin_id       = "${var.project_name}-alb-origin01"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods  = ["GET", "HEAD"]

    # TODO: students choose cache policy / origin request policy for their app type
    # For APIs, typically forward all headers/cookies/querystrings.
    
    # forwarded_values {
    #   query_string = true
    #   headers      = ["*"]
    #   cookies { forward = "all" }
    # }

  cache_policy_id          = aws_cloudfront_cache_policy.jalen_cache_api_disabled01.id
  origin_request_policy_id = aws_cloudfront_origin_request_policy.jalen_orp_api01.id
  # cache_policy_id          = data.aws_cloudfront_cache_policy.caching_optimized.id
  # origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
  }

  # Explanation: Attach WAF at the edge — now WAF moved to CloudFront.
  web_acl_id = aws_wafv2_web_acl.jalen_cf_waf01.arn

  # TODO: students set aliases for jalen-growl.com and app.jalen-growl.com
  aliases = [
    var.domain_name,
    "${var.app_subdomain}.${var.domain_name}"
  ]

  # TODO: students must use ACM cert in us-east-1 for CloudFront
  viewer_certificate {
    acm_certificate_arn      = var.cloudfront_acm_cert_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

# Explanation: Static behavior is the speed lane—jalen caches it hard for performance.
# ordered_cache_behavior {
#   path_pattern           = "/static/*"
#   target_origin_id       = "${var.project_name}-alb-origin01"
#   viewer_protocol_policy = "redirect-to-https"

#   allowed_methods = ["GET","HEAD","OPTIONS"]
#   cached_methods  = ["GET","HEAD"]

#   cache_policy_id            = aws_cloudfront_cache_policy.jalen_cache_static01.id
#   origin_request_policy_id   = aws_cloudfront_origin_request_policy.jalen_orp_static01.id
#   response_headers_policy_id = aws_cloudfront_response_headers_policy.jalen_rsp_static01.id
# }

}


#############################################################################################################


data "aws_route53_zone" "jalen_domain" {
  name = "project2domain.com." # Note the trailing dot is recommended
}

# Explanation: DNS now points to CloudFront — nobody should ever see the ALB again.
resource "aws_route53_record" "jalen_apex_to_cf01" {
  zone_id = data.aws_route53_zone.jalen_domain.zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.jalen_cf01.domain_name
    zone_id                = aws_cloudfront_distribution.jalen_cf01.hosted_zone_id
    evaluate_target_health = false
  }
}

# Explanation: app.jalen-growl.com also points to CloudFront — same doorway, different sign.
resource "aws_route53_record" "jalen_app_to_cf01" {
  zone_id = data.aws_route53_zone.jalen_domain.zone_id
  name    = "${var.app_subdomain}.${var.domain_name}"
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.jalen_cf01.domain_name
    zone_id                = aws_cloudfront_distribution.jalen_cf01.hosted_zone_id
    evaluate_target_health = false
  }
}


