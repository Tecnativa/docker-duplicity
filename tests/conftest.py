import json
import logging
from contextlib import contextmanager
from time import sleep

import pytest
from plumbum import ProcessExecutionError, local
from plumbum.cmd import docker
from python_on_whales import docker as pywhales_docker

_logger = logging.getLogger(__name__)


def pytest_configure():
    pytest.MIN_PG = "10"
    pytest.MAX_PG = "18"


def pytest_addoption(parser):
    """Allow prebuilding image for local testing."""
    parser.addoption(
        "--prebuild",
        action="store_true",
        help="Build local image before testing",
    )
    parser.addoption(
        "--image",
        action="store",
        default="tecnativa/docker-duplicity-testing",
        help="Specify testing image name",
    )


def pytest_sessionstart(session):
    """Build the images once, before xdist starts its workers."""
    config = session.config
    is_xdist_worker = hasattr(config, "workerinput")
    if is_xdist_worker or not config.getoption("--prebuild"):
        return
    pywhales_docker.buildx.bake(
        files=[config.rootpath / "docker-bake.hcl"],
        load=True,
        variables={
            "IMAGE_NAME": config.getoption("--image"),
            "REGISTRIES": "docker.io",
        },
    )


@pytest.fixture(scope="session")
def image(request):
    """Get image name."""
    return request.config.getoption("--image")


@pytest.fixture(scope="session")
def container_factory(image):
    """A context manager that starts the docker container."""

    @contextmanager
    def _container(tag_name, dbver=None, run_args=()):
        container_id = None
        # The base flavor is published without suffix
        image_name = image if tag_name == "base" else f"{image}-{tag_name}"
        _logger.info(f"Starting {image_name} container")
        try:
            docker_cmd = ["container", "run", "--detach"]
            if dbver:
                docker_cmd.append(f"--env=DB_VERSION={dbver}")
            docker_cmd.extend(run_args)
            docker_cmd.append(image_name)
            container_id = docker(*docker_cmd).strip()
            sleep(15)  # Wait for the service
            with local.env():
                yield container_id
        finally:
            if container_id:
                _logger.info(f"Removing {container_id}...")
                docker(
                    "container",
                    "rm",
                    "-f",
                    container_id,
                )

    return _container


def _normalize_inspect_ip(container_info: dict) -> dict:
    """Ensure container_info['NetworkSettings']['IPAddress'] exists.

    Newer Docker versions (and user-defined networks) may leave
    NetworkSettings.IPAddress empty / absent. The per-network IP lives in
    NetworkSettings.Networks[<name>].IPAddress.
    """
    ns = container_info.get("NetworkSettings") or {}
    # If IPAddress is already present and non-empty, keep it.
    ip = ns.get("IPAddress")
    if ip:
        return container_info

    networks = ns.get("Networks") or {}
    for net_data in networks.values():
        cand = (net_data or {}).get("IPAddress")
        if cand:
            ns["IPAddress"] = cand
            container_info["NetworkSettings"] = ns
            return container_info

    # No IP found; leave as-is (tests will fail with clearer error later).
    return container_info


@pytest.fixture
def postgres_factory():
    """Give a running postgres container ID."""

    @contextmanager
    def _container_info(dbver):
        container_id = docker(
            "container",
            "run",
            "--detach",
            "--env=POSTGRES_USER=postgres",
            "--env=POSTGRES_PASSWORD=password",
            f"postgres:{dbver or pytest.MIN_PG}-alpine",
        ).strip()
        container_info = json.loads(docker("container", "inspect", container_id))[0]
        container_info = _normalize_inspect_ip(container_info)
        for attempt in range(10):
            _logger.debug("Attempt %d of waiting for postgres to start.", attempt)
            try:
                docker(
                    "container", "exec", "--user=postgres", container_id, "psql", "-l"
                )
                break
            except ProcessExecutionError:
                sleep(3)
                if attempt == 9:
                    raise
        yield container_info
        _logger.info(f"Removing {container_id}...")
        docker("container", "rm", "-f", container_id)

    return _container_info
