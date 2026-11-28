import * as os from 'node:os';

function addressRank(ip: string): number {
  if (ip.startsWith('192.168.')) {
    return 0;
  }
  if (ip.startsWith('10.')) {
    return 1;
  }
  if (ip.startsWith('172.')) {
    const second = Number(ip.split('.')[1]);
    if (second >= 16 && second <= 31) {
      return 2;
    }
  }
  return 3;
}

export function rankLanAddresses(
  interfaces: NodeJS.Dict<os.NetworkInterfaceInfo[]>,
): string[] {
  const seen = new Set<string>();
  const candidates: string[] = [];

  for (const entries of Object.values(interfaces)) {
    if (!entries) {
      continue;
    }
    for (const info of entries) {
      if (info.family !== 'IPv4' || info.internal) {
        continue;
      }
      if (info.address.startsWith('169.254.')) {
        continue;
      }
      if (!seen.has(info.address)) {
        seen.add(info.address);
        candidates.push(info.address);
      }
    }
  }

  return candidates.sort((a, b) => addressRank(a) - addressRank(b));
}

export function getLanAddresses(): string[] {
  return rankLanAddresses(os.networkInterfaces());
}

