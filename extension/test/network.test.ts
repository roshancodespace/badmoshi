import type * as os from 'node:os';
import { describe, expect, it } from 'vitest';
import { rankLanAddresses } from '../src/core/network.js';

function iface(address: string, internal = false, family: 'IPv4' | 'IPv6' = 'IPv4'): os.NetworkInterfaceInfo {
  return {
    address,
    netmask: '255.255.255.0',
    family,
    mac: '00:00:00:00:00:00',
    internal,
    cidr: `${address}/24`,
  };
}

describe('rankLanAddresses', () => {
  it('skips internal, IPv6, and 169.254.* link-local addresses', () => {
    const result = rankLanAddresses({
      lo: [iface('127.0.0.1', true)],
      link: [iface('169.254.10.2')],
      v6: [iface('fe80::1', false, 'IPv6')],
      eth0: [iface('192.168.1.50')],
    });
    expect(result).toEqual(['192.168.1.50']);
  });

  it('orders 192.168.* -> 10.* -> 172.16-31.* -> others', () => {
    const result = rankLanAddresses({
      other: [iface('172.32.0.1'), iface('100.64.0.1')],
      docker: [iface('172.17.0.1')],
      vpn: [iface('10.0.0.5')],
      wifi: [iface('192.168.0.42')],
    });
    expect(result).toEqual([
      '192.168.0.42',
      '10.0.0.5',
      '172.17.0.1',
      '172.32.0.1',
      '100.64.0.1',
    ]);
  });

  it('deduplicates identical addresses', () => {
    const result = rankLanAddresses({
      a: [iface('192.168.1.10')],
      b: [iface('192.168.1.10')],
    });
    expect(result).toEqual(['192.168.1.10']);
  });
});

