#!/usr/bin/env python3
"""Check the cleartext policy in a linked APK, not the Gradle source tree."""
import argparse
import ipaddress
import os
from pathlib import Path
import re
import subprocess
import sys
from xml.etree.ElementTree import Element
from zipfile import BadZipFile, ZipFile


ANDROID = 'http://schemas.android.com/apk/res/android'
RESOURCE = 'xml/fukong_network_security_config'
DEFAULTS = {'localhost', '127.0.0.1', '10.0.2.2'}
PRIVATE = tuple(map(ipaddress.IPv4Network, ('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16')))


class PolicyError(ValueError):
    pass


def require(condition, reason):
    if not condition:
        raise PolicyError(reason)


def xmltree(dump):
    """Read aapt2's indented E/A/T records; never silently drop unknown content."""
    roots = []
    stack = []
    for line in dump.splitlines():
        if not line.strip():
            continue
        match = re.fullmatch(r'( *)([NEAT]): (.*)', line)
        require(match, f'unrecognized xmltree record: {line}')
        spaces, kind, value = match.groups()
        depth = len(spaces)
        if kind == 'N':  # a namespace declaration, not an XML node
            continue
        while stack and stack[-1][0] >= depth:
            stack.pop()
        if kind == 'E':
            tag = re.sub(r' \(line=\d+\)$', '', value)
            node = Element(tag)
            if stack:
                stack[-1][1].append(node)
            else:
                roots.append(node)
            stack.append((depth, node))
        else:
            require(stack, f'orphan xmltree record: {line}')
            node = stack[-1][1]
            if kind == 'A':
                key, sep, val = value.partition('=')
                require(sep and key not in node.attrib, f'invalid/duplicate attribute: {key}')
                node.set(key, val)
            else:
                text = re.fullmatch(r"'(.*)'", value) or re.fullmatch(r'"(.*)"', value)
                require(text and node.text is None, f'unrecognized/repeated text: {value}')
                node.text = text[1]
    require(len(roots) == 1, 'expected one XML root')
    return roots[0]


def manifest_reference(dump):
    root = xmltree(dump)
    apps = root.findall('application')
    require(root.tag == 'manifest' and len(apps) == 1, 'expected one manifest/application')
    attrs = apps[0].attrib
    # These are Android framework attribute IDs, not app-local attributes with similar names.
    require(attrs.get(f'{ANDROID}:usesCleartextTraffic(0x010104ec)') == 'false',
            'application must set android:usesCleartextTraffic=false')
    ref = attrs.get(f'{ANDROID}:networkSecurityConfig(0x01010527)', '')
    match = re.fullmatch(r'@(0x[\da-fA-F]{8})', ref)
    require(match, 'application must reference android:networkSecurityConfig by resource ID')
    return match[1].lower()


def xml_path(table, ref):
    """Resolve the exact manifest ID. A decoy at the expected filename proves nothing."""
    rows = table.splitlines()
    entries = [(i, m) for i, row in enumerate(rows)
               if (m := re.fullmatch(r'( *)resource (0x[0-9a-fA-F]{8}) (\S+)(?: .*)?', row))
               and m[2].lower() == ref]
    require(len(entries) == 1, f'missing or ambiguous resource {ref}')
    index, entry = entries[0]
    require(entry[3] == RESOURCE, f'{ref} resolves to {entry[3]}, expected {RESOURCE}')
    values = []
    for row in rows[index + 1:]:
        if not row.strip():
            continue
        if len(row) - len(row.lstrip()) <= len(entry[1]):
            break
        values.append(row.strip())
    require(len(values) == 1, 'policy must have one default resource and no configuration variants')
    match = re.fullmatch(r'\(\) \(file\) (res/[\w./-]+\.xml)(?: type=XML)?', values[0])
    require(match and '..' not in match[1].split('/'), 'policy must resolve to a compiled XML file')
    return match[1]


def allowed_host(host):
    if host in DEFAULTS:
        return True
    try:
        ip = ipaddress.IPv4Address(host)
    except ipaddress.AddressValueError:
        return False
    return str(ip) == host and any(ip in net for net in PRIVATE)


def check_policy(dump):
    root = xmltree(dump)
    require(root.tag == 'network-security-config' and not root.attrib and not root.text,
            'invalid network-security-config root')
    require(len(root.findall('base-config')) == 1, 'expected exactly one base-config')
    seen = set()
    for config in root:
        require(config.tag in ('base-config', 'domain-config'), f'unexpected policy element: {config.tag}')
        base = config.tag == 'base-config'
        flag = 'false' if base else 'true'
        require(config.attrib == {'cleartextTrafficPermitted': flag} and not config.text,
                f'{config.tag} must set only cleartextTrafficPermitted={flag}')
        if base:
            require(not len(config), 'base-config must be empty')
            continue
        require(len(config), 'empty domain-config')
        for domain in config:
            require(domain.tag == 'domain' and not len(domain), f'unexpected/nested element: {domain.tag}')
            require(domain.attrib in ({}, {'includeSubdomains': 'false'}),
                    'domain must be exact (no subdomains or other attributes)')
            host = domain.text or ''
            require(allowed_host(host), f'not an allowed exact host: {host!r}')
            require(host not in seen, f'duplicate domain: {host}')
            seen.add(host)
    require(DEFAULTS <= seen, f'missing required domains: {sorted(DEFAULTS - seen)}')


def check_apk(apk, aapt2):
    def dump(*args):
        result = subprocess.run([aapt2, 'dump', *args, apk], capture_output=True,
                                encoding='utf-8', check=False)
        require(result.returncode == 0, f'aapt2 dump {args[0]} failed: {result.stderr.strip()}')
        return result.stdout

    with ZipFile(apk) as archive:
        names = archive.namelist()
        for name in ('AndroidManifest.xml', 'resources.arsc'):
            require(names.count(name) == 1, f'expected one APK entry: {name}')
        ref = manifest_reference(dump('xmltree', '--file', 'AndroidManifest.xml'))
        path = xml_path(dump('resources'), ref)
        require(names.count(path) == 1, f'expected one APK entry: {path}')
        check_policy(dump('xmltree', '--file', path))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path, help='final, linked APK')
    parser.add_argument('--aapt2', default=os.environ.get('AAPT2', 'aapt2'), help='aapt2 executable')
    args = parser.parse_args()
    try:
        check_apk(args.apk.resolve(), args.aapt2)
    except (PolicyError, OSError, BadZipFile, UnicodeError) as exc:
        print(f'APK network policy check failed: {exc}', file=sys.stderr)
        return 1
    print('APK_NETWORK_POLICY_OK')
    return 0


if __name__ == '__main__':
    sys.exit(main())
