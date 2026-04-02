# 1. PROVEEDOR Y RED 
provider "aws" {
  region = "us-east-1"
}

# Ssubnet son las divisiones dentro de vpc, se añaden dos para que si una falla, el sistema siga vivo en otra
variable "subnet_ids" {
  default = ["subnet-xxxxxxxx", "subnet-yyyyyyyy"] 
}

# vpc_id es el identificador único que le dice a terraform en el contenedor en el que se debe instalar las máquinas dentro de AWS
variable "vpc_id" {
  default = "vpc-xxxxxxxx"
}

# 2. GRUPOS DE SEGURIDAD(para el balanceador de carga)
resource "aws_security_group" "sg_sistema" {
  name        = "sg_gestion_costos"
  description = "Permitir trafico para el experimento de reportes"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP desde el exterior"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Django Port"
    from_port   = 8000
    to_port     = 8000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. BALANCEADOR DE CARGA (ALB)
resource "aws_lb" "alb_reportes" {
  name               = "alb-reportes-financieros"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.sg_sistema.id]
  subnets            = var.subnet_ids
}

resource "aws_lb_target_group" "tg_backend" {
  name     = "tg-backend-django"
  port     = 8000
  protocol = "HTTP"
  vpc_id   = var.vpc_id
  
  health_check {
    path = "/health/" 
  }
}

resource "aws_lb_listener" "front_end" {
  load_balancer_arn = aws_lb.alb_reportes.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg_backend.arn
  }
}

# 4. INSTANCIAS DEL BACKEND (Manejador de Reportes)
resource "aws_instance" "manejador_reportes" {
  count         = 2
  ami           = "ami-0c55b159cbfafe1f0" # Ubuntu 24.04 LTS
  instance_type = "t3.small"            

  tags = {
    Name = "Manejador-Reportes-${count.index + 1}"
  }
}

resource "aws_lb_target_group_attachment" "attach_backend" {
  count            = 2
  target_group_arn = aws_lb_target_group.tg_backend.arn
  target_id        = aws_instance.manejador_reportes[count.index].id
  port             = 8000
}

# 5. COMPONENTES ASÍNCRONOS (Broker y Worker)
resource "aws_instance" "rabbitmq" {
  ami           = "ami-0c55b159cbfafe1f0"
  instance_type = "t2.nano"
  tags = {
    Name = "RabbitMQ-Broker"
  }
}

resource "aws_instance" "analysis_worker" {
  ami           = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.medium"
  tags = {
    Name = "Analysis-Worker-AnalizadorDeDatosCloud"
  }
}

# 6. SALIDA (Output)--->los mensajes pa debuggear
output "url_sistema" {
  value       = aws_lb.alb_reportes.dns_name
  description = "DNS del balanceador para las pruebas de 12,000 usuarios"
}