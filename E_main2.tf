############################################
# Application Load Balancer
############################################

# Explanation: The ALB is your public customs checkpoint — it speaks TLS and forwards to private targets.
resource "aws_lb" "jalen_alb01" {
  name               = "${var.project_name}-alb01"
  load_balancer_type = "application"
  internal           = false

  security_groups = [aws_security_group.jalen_alb_sg01.id]
  subnets         = aws_subnet.jalen_public_subnets[*].id

  # TODO: students can enable access logs to S3 as a stretch goal

  tags = {
    Name = "${var.project_name}-alb01"
  }
}


############################################
# Target Group + Attachment
############################################

# Explanation: Target groups are Chewbacca’s “who do I forward to?” list — private EC2 lives here.
resource "aws_lb_target_group" "jalen_tg01" {
  name     = "${var.project_name}-tg01"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.jalen_vpc01.id

  # TODO: students set health check path to something real (e.g., /health)
  health_check {
    enabled             = true
    interval            = 30
    path                = "/health_check"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    matcher             = "200-399"
  }

  tags = {
    Name = "${var.project_name}-tg01"
  }
}

# Explanation: Chewbacca personally introduces the ALB to the private EC2 — “this is my friend, don’t shoot.”
resource "aws_lb_target_group_attachment" "jalen_tg_attach01" {
  target_group_arn = aws_lb_target_group.jalen_tg01.arn
  target_id        = aws_instance.jalen_ec201.id
  port             = 80

  # TODO: students ensure EC2 security group allows inbound from ALB SG on this port (rule above)
}



############################################
# ACM Certificate (TLS) for app.chewbacca-growl.com
############################################

# # Explanation: TLS is the diplomatic passport — browsers trust you, and Chewbacca stops growling at plaintext.
# resource "aws_acm_certificate" "jalen_acm_cert01" {
#   domain_name       = "project2domain.com"
#   validation_method = var.certificate_validation_method
#   # TODO: students can add subject_alternative_names like var.domain_name if desired
#   tags = {
#     Name = "${var.project_name}-acm-cert01"
#   }
# }

# TODO: students implement aws_route53_record(s) if they manage DNS in Route53.
#resource "aws_route53_record" "jalen_acm_validation" {}

# Explanation: Once validated, ACM becomes the “green checkmark” — until then, ALB HTTPS won’t work.
#resource "aws_acm_certificate_validation" "jalen_acm_validation01" {
#  certificate_arn = aws_acm_certificate.jalen_acm_cert01.arn
  # TODO: if using DNS validation, students must pass validation_record_fqdns
  # validation_record_fqdns = [aws_route53_record.chewbacca_acm_validation.fqdn]
  #}


############################################
# ALB Listeners: HTTP -> HTTPS redirect, HTTPS -> TG
############################################

# Explanation: HTTP listener is the decoy airlock — it redirects everyone to the secure entrance.
resource "aws_lb_listener" "jalen_http_listener01" {
  load_balancer_arn = aws_lb.jalen_alb01.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# Explanation: HTTPS listener is the real hangar bay — TLS terminates here, then traffic goes to private targets.
resource "aws_lb_listener" "jalen_https_listener01" {
  load_balancer_arn = aws_lb.jalen_alb01.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = "arn:aws:acm:us-east-2:905418326087:certificate/387a298a-7609-45ab-8646-7817cf045082"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.jalen_tg01.arn
  }

  #depends_on = [aws_acm_certificate_validation.jalen_acm_validation01]
}


############################################
# WAFv2 Web ACL (Basic managed rules)
############################################

# Explanation: WAF is the shield generator — it blocks the cheap blaster fire before it hits your ALB.
resource "aws_wafv2_web_acl" "jalen_waf01" {
  count = var.enable_waf ? 1 : 0

  name  = "${var.project_name}-waf01"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.project_name}-waf01"
    sampled_requests_enabled   = true
  }

  # Explanation: AWS managed rules are like hiring Rebel commandos — they’ve seen every trick.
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
      metric_name                = "${var.project_name}-waf-common"
      sampled_requests_enabled   = true
    }
  }

  tags = {
    Name = "${var.project_name}-waf01"
  }
}

# Explanation: Attach the shield generator to the customs checkpoint — ALB is now protected.
resource "aws_wafv2_web_acl_association" "jalen_waf_assoc01" {
  count = var.enable_waf ? 1 : 0

  resource_arn = aws_lb.jalen_alb01.arn
  web_acl_arn  = aws_wafv2_web_acl.jalen_waf01[0].arn
}

