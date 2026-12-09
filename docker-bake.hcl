variable "IMAGE_NAME" {
  default = "tecnativa/docker-duplicity"
}

# CI overrides it, because the base image is published without suffix
variable "BASE_IMAGE_NAME" {
  default = "${IMAGE_NAME}-base"
}

variable "VERSIONS" {
  type    = list(string)
  default = ["latest"]
}

# Optional suffix appended to every tag
variable "TAG_SUFFIX" {
  default = ""
}
variable "TAG" {
  default = "latest"
}
variable "REGISTRIES" {
  type    = list(string)
  default = ["docker.io", "ghcr.io"]
}

variable "ATTEST" {
  type    = bool
  default = false
}

# USed in ci to add labels automatically
target "docker-metadata-action" {}

target "_common" {
  inherits   = ["docker-metadata-action"]
  context    = "."
  dockerfile = "Dockerfile"
  platforms  = []
  attest     = ATTEST ? ["type=sbom", "type=provenance,mode=max"] : []
}

target "base" {
  inherits = ["_common"]
  target   = "base"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${BASE_IMAGE_NAME}:${TAG}${TAG_SUFFIX}"
  ]

}

target "s3" {
  inherits = ["_common"]
  target   = "s3"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-s3:${TAG}${TAG_SUFFIX}"
  ]
}

target "docker" {
  inherits = ["_common"]
  target   = "docker"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-docker:${TAG}${TAG_SUFFIX}"
  ]
}

target "docker-s3" {
  inherits = ["_common"]
  target   = "docker-s3"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-docker-s3:${TAG}${TAG_SUFFIX}"
  ]
}

target "postgres" {
  inherits = ["_common"]
  target   = "postgres"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-postgres:${TAG}${TAG_SUFFIX}"
  ]
}

target "postgres-s3" {
  inherits = ["_common"]
  target   = "postgres-s3"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-postgres-s3:${TAG}${TAG_SUFFIX}"
  ]
}

target "postgres-multi" {
  inherits = ["_common"]
  target   = "postgres-multi"
  tags = [
    for registry in REGISTRIES :
    "${registry}/${IMAGE_NAME}-postgres-multi:${TAG}${TAG_SUFFIX}"
  ]
}

group "default" {
  targets = [
    "base",
    "docker",
    "docker-s3",
    "postgres",
    "postgres-s3",
    "postgres-multi",
    "s3",
  ]
}
