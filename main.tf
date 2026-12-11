provider "aws" {
  region = "us-east-1"
}

// GRUPOS DE SEGURIDAD INSTANCIAS
resource "aws_security_group" "mi-sg-instancias" {
  name        = "mi-sg-instancias"
  description = "SG para instancias"
  vpc_id      = "vpc-0b00fca964fd3d8d5"
}

// GRUPOS DE SEGURIDAD ALB
resource "aws_security_group" "mi-sg-alb" {
  name        = "mi-sg-alb"
  description = "SG para alb"
  vpc_id      = "vpc-0b00fca964fd3d8d5"
}

// REGLAS DE SEGURIDAD PARA INSTANCIAS -----------------------------------------------------
// Reglas de entrada

// HTTP
resource "aws_vpc_security_group_ingress_rule" "ingreso_http_instancias" {
  security_group_id            = aws_security_group.mi-sg-instancias.id
  referenced_security_group_id = aws_security_group.mi-sg-alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

// SSH
resource "aws_vpc_security_group_ingress_rule" "ingreso_ssh_instancias" {
  security_group_id = aws_security_group.mi-sg-instancias.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

// Reglas de salida

// All Trafic
resource "aws_vpc_security_group_egress_rule" "salida_all_trafic_instancias" {
  security_group_id = aws_security_group.mi-sg-instancias.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

// REGLAS DE SEGURIDAD PARA ALB -----------------------------------------------------
// Reglas de entrada

// HTTP
resource "aws_vpc_security_group_ingress_rule" "ingreso_http_alb" {
  security_group_id = aws_security_group.mi-sg-alb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

// Reglas de salida

// HTTP
resource "aws_vpc_security_group_egress_rule" "salida_http_alb" {
  security_group_id            = aws_security_group.mi-sg-alb.id
  referenced_security_group_id = aws_security_group.mi-sg-instancias.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

// CREAR ALB
resource "aws_alb" "mi-alb" {
  name               = "mi-alb"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-alb.id]
  subnets = ["subnet-0ab93f67c68ff46f4",
    "subnet-074c101ecd47cd1d7",
    "subnet-038e1dee80502abfd",
    "subnet-0367b231c90c185b3",
    "subnet-0463f1c3979338547",
  "subnet-00c3c4e86916d37fe"]
  tags = {
    Name = "Mi-alb"
  }
}

// CREAR TARGET GROUP
resource "aws_alb_target_group" "mi-target-group" {
  name                          = "mi-target-group"
  port                          = 80
  protocol                      = "HTTP"
  protocol_version              = "HTTP1"
  target_type                   = "instance"
  vpc_id                        = "vpc-0b00fca964fd3d8d5"
  load_balancing_algorithm_type = "round_robin"
  health_check {
    enabled             = true
    port                = 80
    protocol            = "HTTP"
    path                = "/health.html"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200"
  }
}

// CREAR LISTENER
resource "aws_alb_listener" "mi-listener" {
  load_balancer_arn = aws_alb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_alb_target_group.mi-target-group.arn
  }
}

// CREAR INSTANCIAS EC2
resource "aws_instance" "mi-instancia-ec2" {
  ami                    = "ami-03131b864b200af53"
  instance_type          = "t2.micro"
  key_name               = "mi-par-clabees-elb"
  count                  = 3
  vpc_security_group_ids = [aws_security_group.mi-sg-instancias.id]
  user_data              = <<-EOF
#!/bin/bash

dnf update -y

dnf install -y httpd git

systemctl enable --now httpd

git clone https://github.com/edison-89/app-web-cloud.git /tmp/app-web-cloud

cp -r /tmp/app-web-cloud/. /var/www/html/

sed -i "s/HOSTNAME/$(hostname)/g" /var/www/html/index.html

echo "OK" > /var/www/html/health.html

systemctl restart httpd

EOF
  tags = {
    Name = "Mi-instancia-ec2-${count.index + 1}"
  }
}

// ASOCIAR LAS INSTANCIAS AL TARGET GROUP
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
  count            = 3
  target_group_arn = aws_alb_target_group.mi-target-group.arn
  target_id        = aws_instance.mi-instancia-ec2[count.index].id
  port             = 80
}

