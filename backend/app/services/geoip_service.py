"""Country of the client IP, resolved when a session is opened."""

import ipaddress
import logging
from threading import Lock

import requests
from fastapi import Request

logger = logging.getLogger(__name__)

_LOCAL_COUNTRY = "Локальная сеть"
_cache: dict[str, str] = {}
_cache_lock = Lock()


def client_ip(request: Request) -> str | None:
    """Client address as seen at the edge.

    Caddy and nginx sit on the Docker network, so the socket peer and
    X-Real-IP are private. The public address is the rightmost global
    hop in X-Forwarded-For — the one the nearest proxy appended.
    A directly reachable public peer is used as-is, so a caller cannot
    spoof the header when nothing is proxying.
    """
    peer = _peer_address(request)
    if peer is not None and _is_public(peer):
        return str(peer)

    forwarded = _forwarded_addresses(request)
    for address in forwarded:
        if _is_public(address):
            return str(address)

    real = _header_address(request, "x-real-ip")
    if real is not None and _is_public(real):
        return str(real)

    if forwarded:
        return str(forwarded[0])
    if real is not None:
        return str(real)
    if peer is not None:
        return str(peer)
    return None


def country_for_ip(ip: str | None) -> str | None:
    """Country and address, e.g. ``Россия · 95.165.1.2``.

    Private and loopback addresses stay labeled as the local network,
    with the address still shown.
    """
    address = _parse_ip(ip or "")
    if address is None:
        return None
    key = str(address)
    if not _is_public(address):
        # Docker publishes the API on localhost, so the socket peer is the
        # bridge gateway, not the browser. There is no forwarded client
        # address in that case: the public address is the one this host
        # uses outbound. A real client IP from the proxy is already public
        # and does not reach this branch.
        discovered = _public_ip_of_this_host()
        if discovered and discovered != key:
            return country_for_ip(discovered)
        return f"{_LOCAL_COUNTRY} · {key}"

    with _cache_lock:
        cached = _cache.get(key)
    if cached is None:
        cached = _lookup_public(key)
        if cached:
            _remember(key, cached)
    if not cached:
        return key
    suffix = f" · {key}"
    room = 128 - len(suffix)
    if room < 1:
        return key[:128]
    return f"{cached[:room]}{suffix}"


def _peer_address(request: Request):
    if request.client is None:
        return None
    return _parse_ip(request.client.host or "")


def _header_address(request: Request, name: str):
    raw = request.headers.get(name)
    if not raw:
        return None
    return _parse_ip(raw.split(",")[0])


def _forwarded_addresses(request: Request) -> list:
    raw = request.headers.get("x-forwarded-for")
    if not raw:
        return []
    # Rightmost hop is the one added by the proxy closest to this process.
    addresses = []
    for part in reversed(raw.split(",")):
        parsed = _parse_ip(part)
        if parsed is not None:
            addresses.append(parsed)
    return addresses


def _is_public(address: ipaddress.IPv4Address | ipaddress.IPv6Address) -> bool:
    return bool(address.is_global)


def _parse_ip(value: str) -> ipaddress.IPv4Address | ipaddress.IPv6Address | None:
    try:
        address = ipaddress.ip_address(value.strip())
    except ValueError:
        return None
    if isinstance(address, ipaddress.IPv6Address) and address.ipv4_mapped is not None:
        return address.ipv4_mapped
    return address


def _remember(ip: str, country: str) -> None:
    with _cache_lock:
        if len(_cache) > 2048:
            _cache.clear()
        _cache[ip] = country


def _public_ip_of_this_host() -> str | None:
    with _cache_lock:
        cached = _cache.get("*")
    if cached:
        return cached
    payload = _geo_payload(None)
    if payload is None:
        return None
    address = _parse_ip(str(payload.get("ip") or ""))
    if address is None or not _is_public(address):
        return None
    ip = str(address)
    country = _country_name(payload)
    if country:
        _remember(ip, country)
    _remember("*", ip)
    return ip


def _lookup_public(ip: str) -> str | None:
    payload = _geo_payload(ip)
    if payload is None:
        return None
    return _country_name(payload)


def _geo_payload(ip: str | None) -> dict | None:
    url = "https://ipwho.is/" if not ip else f"https://ipwho.is/{ip}"
    try:
        response = requests.get(url, params={"lang": "ru"}, timeout=3)
        response.raise_for_status()
        payload = response.json()
    except Exception:
        logger.info("IP country lookup failed")
        return None
    if not isinstance(payload, dict) or payload.get("success") is not True:
        return None
    return payload


def _country_name(payload: dict) -> str | None:
    country = payload.get("country")
    if not isinstance(country, str):
        return None
    country = country.strip()
    if not country:
        return None
    return country[:128]
