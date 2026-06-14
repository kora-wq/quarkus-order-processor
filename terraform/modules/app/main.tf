# ---------------------------------------------------------------------------
# Application workload (Kubernetes provider)
#
# Mirrors the kustomize manifests under k8s/ but rendered by Terraform so the
# whole stack is one apply. Includes namespace, IRSA-annotated service account,
# ConfigMap, Secret, Deployment (probes + hardened securityContext + topology
# spread), Service, HPA, and an optional ALB Ingress with TLS + WAF.
# ---------------------------------------------------------------------------

locals {
  labels = {
    "app.kubernetes.io/name"      = "order-processor"
    "app.kubernetes.io/component" = "api"
    "app.kubernetes.io/part-of"   = "order-processor"
  }

  match_labels = {
    "app.kubernetes.io/name" = "order-processor"
  }
}

resource "kubernetes_namespace" "this" {
  metadata {
    name   = var.namespace
    labels = local.labels
  }
}

resource "kubernetes_service_account" "this" {
  metadata {
    name      = var.service_account_name
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
    annotations = {
      "eks.amazonaws.com/role-arn" = var.app_role_arn
    }
  }
}

resource "kubernetes_config_map" "this" {
  metadata {
    name      = "${var.service_account_name}-config"
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
  }
  data = var.config_env
}

resource "kubernetes_secret" "this" {
  metadata {
    name      = "${var.service_account_name}-secrets"
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
  }
  data = var.secret_env
  type = "Opaque"
}

resource "kubernetes_deployment" "this" {
  metadata {
    name      = var.service_account_name
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
  }

  spec {
    replicas = var.replicas

    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "1"
        max_unavailable = "0"
      }
    }

    selector {
      match_labels = local.match_labels
    }

    template {
      metadata {
        labels = local.labels
        annotations = {
          "prometheus.io/scrape" = "true"
          "prometheus.io/path"   = "/q/metrics"
          "prometheus.io/port"   = tostring(var.container_port)
          # Force a rollout when config/secret content changes.
          "checksum/config" = sha256(jsonencode(var.config_env))
          "checksum/secret" = sha256(jsonencode(var.secret_env))
        }
      }

      spec {
        service_account_name             = kubernetes_service_account.this.metadata[0].name
        termination_grace_period_seconds = 60

        security_context {
          run_as_non_root = true
          run_as_user     = 185
          run_as_group    = 185
          fs_group        = 185
          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        topology_spread_constraint {
          max_skew           = 1
          topology_key       = "topology.kubernetes.io/zone"
          when_unsatisfiable = "DoNotSchedule"
          label_selector {
            match_labels = local.match_labels
          }
        }

        topology_spread_constraint {
          max_skew           = 1
          topology_key       = "kubernetes.io/hostname"
          when_unsatisfiable = "ScheduleAnyway"
          label_selector {
            match_labels = local.match_labels
          }
        }

        container {
          name              = "order-processor"
          image             = var.image
          image_pull_policy = "IfNotPresent"

          port {
            name           = "http"
            container_port = var.container_port
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map.this.metadata[0].name
            }
          }

          # The Secret is always created (empty when no secret_env is supplied);
          # referencing an empty Secret is valid and avoids deriving for_each
          # from a sensitive value.
          env_from {
            secret_ref {
              name = kubernetes_secret.this.metadata[0].name
            }
          }

          resources {
            requests = {
              cpu    = var.cpu_request
              memory = var.memory_request
            }
            limits = {
              cpu    = var.cpu_limit
              memory = var.memory_limit
            }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }

          volume_mount {
            name       = "tmp"
            mount_path = "/tmp"
          }
          volume_mount {
            name       = "jboss-run"
            mount_path = "/opt/jboss/container/java/run"
          }

          startup_probe {
            http_get {
              path = "/q/health/live"
              port = "http"
            }
            initial_delay_seconds = 10
            period_seconds        = 5
            failure_threshold     = 12
            timeout_seconds       = 3
          }

          liveness_probe {
            http_get {
              path = "/q/health/live"
              port = "http"
            }
            period_seconds    = 15
            failure_threshold = 3
            timeout_seconds   = 5
          }

          readiness_probe {
            http_get {
              path = "/q/health/ready"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 10
            failure_threshold     = 3
            timeout_seconds       = 5
          }
        }

        volume {
          name = "tmp"
          empty_dir {
            medium     = "Memory"
            size_limit = "64Mi"
          }
        }
        volume {
          name = "jboss-run"
          empty_dir {
            medium     = "Memory"
            size_limit = "16Mi"
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "this" {
  metadata {
    name      = var.service_account_name
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
  }

  spec {
    type     = "ClusterIP"
    selector = local.match_labels

    port {
      name        = "http"
      port        = 80
      target_port = "http"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "this" {
  metadata {
    name      = var.service_account_name
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
  }

  spec {
    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment.this.metadata[0].name
    }

    min_replicas = var.hpa_min_replicas
    max_replicas = var.hpa_max_replicas

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          average_utilization = 65
        }
      }
    }

    metric {
      type = "Resource"
      resource {
        name = "memory"
        target {
          type                = "Utilization"
          average_utilization = 70
        }
      }
    }

    behavior {
      scale_up {
        stabilization_window_seconds = 30
        select_policy                = "Max"
        policy {
          type           = "Pods"
          value          = 4
          period_seconds = 60
        }
        policy {
          type           = "Percent"
          value          = 100
          period_seconds = 60
        }
      }
      scale_down {
        stabilization_window_seconds = 300
        select_policy                = "Min"
        policy {
          type           = "Pods"
          value          = 1
          period_seconds = 60
        }
      }
    }
  }
}

resource "kubernetes_ingress_v1" "this" {
  count = var.enable_ingress ? 1 : 0

  metadata {
    name      = var.service_account_name
    namespace = kubernetes_namespace.this.metadata[0].name
    labels    = local.labels
    annotations = merge(
      {
        "kubernetes.io/ingress.class"                = "alb"
        "alb.ingress.kubernetes.io/scheme"           = "internet-facing"
        "alb.ingress.kubernetes.io/target-type"      = "ip"
        "alb.ingress.kubernetes.io/listen-ports"     = "[{\"HTTP\":80},{\"HTTPS\":443}]"
        "alb.ingress.kubernetes.io/ssl-redirect"     = "443"
        "alb.ingress.kubernetes.io/certificate-arn"  = var.acm_certificate_arn
        "alb.ingress.kubernetes.io/healthcheck-path" = "/q/health/ready"
        "alb.ingress.kubernetes.io/backend-protocol" = "HTTP"
      },
      var.enable_waf ? {
        "alb.ingress.kubernetes.io/wafv2-acl-arn" = aws_wafv2_web_acl.this[0].arn
      } : {},
    )
  }

  spec {
    rule {
      host = var.ingress_host != "" ? var.ingress_host : null
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = kubernetes_service.this.metadata[0].name
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }

  depends_on = [kubernetes_deployment.this]
}
