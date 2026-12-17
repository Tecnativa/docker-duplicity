variable "IMAGE_NAME" {
  default = "tecnativa/docker-duplicity"
}

variable "VERSIONS" {
  type    = list(string)
  default = ["latest"]
}

variable "TAG_SUFFIX" {
  default = ""
}
variable "TAG" {
  default = "latest"
}
variable "REGISTRIES" {
  type    = list(string)
  default = ["ghcr.io"]
}

# - name: stage in the Dockerfile, and name of the bake target
# - image: image name, without registry
# - tag_prefix: prepended to every tag
variable "FLAVORS" {
  type = list(object({
    name       = string
    image      = string
    tag_prefix = string
  }))
  default = [
    {
      name       = "base"
      image      = "${IMAGE_NAME}"
      tag_prefix = ""
    },
    {
      name       = "docker"
      image      = "${IMAGE_NAME}-docker"
      tag_prefix = ""
    },
    {
      name       = "docker-s3"
      image      = "${IMAGE_NAME}-docker-s3"
      tag_prefix = ""
    },
    {
      name       = "postgres"
      image      = "${IMAGE_NAME}-postgres"
      tag_prefix = ""
    },
    {
      name       = "postgres-s3"
      image      = "${IMAGE_NAME}-postgres-s3"
      tag_prefix = ""
    },
    {
      name       = "postgres-multi"
      image      = "${IMAGE_NAME}-postgres-multi"
      tag_prefix = ""
    },
    {
      name       = "s3"
      image      = "${IMAGE_NAME}-s3"
      tag_prefix = ""
    },
  ]
}

variable "ATTEST" {
  type    = bool
  default = false
}

# Used in ci to add labels automatically
target "docker-metadata-action" {}

target "image" {
  inherits = ["docker-metadata-action"]
  matrix = {
    flavor = FLAVORS
  }
  name       = flavor.name
  context    = "."
  dockerfile = "Dockerfile"
  target     = flavor.name
  tags = [
    for registry in REGISTRIES : "${registry}/${flavor.image}:${flavor.tag_prefix}${TAG}${TAG_SUFFIX}"
  ]
  attest = ATTEST ? ["type=sbom", "type=provenance,mode=max"] : []
}

group "default" {
  targets = ["image"]
}
