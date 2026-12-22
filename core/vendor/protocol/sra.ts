/**
 * Fair-deal primitives built on mental-poker-toolkit's SRA (commutative RSA) classes.
 *
 * See docs/PROTOCOL.md for the full protocol. Summary:
 *  - All players share primes p, q (published by the keygen seat). Each player keeps secret
 *    exponents e (encrypt) and d = e^-1 mod phi (decrypt).
 *  - Tile ids are encoded as small integers that are quadratic residues mod p and mod q, so the
 *    ciphertext's Legendre symbols leak nothing about the tile.
 *  - Shuffle phase: every player encrypts every card with a main key and shuffles.
 *  - Lock phase: every player removes its main key and adds an individual key per position, and
 *    publishes a SHA-256 commitment to each individual decryption key.
 *  - A card is revealed with the four individual decryption keys; each key is checked against its
 *    commitment, so nobody can forge a key that decrypts to a tile of their choosing.
 */
import { modPow, prime } from 'bigint-crypto-utils';
import {
  DecryptionKey,
  EncodedDeck,
  EncryptionKey,
  PublicKey,
  ShamirRivestAdleman,
  generateShamirRivestAdleman,
} from 'mental-poker-toolkit';
import { sha256 } from '@noble/hashes/sha2.js';
import { bytesToHex, utf8ToBytes } from '@noble/hashes/utils.js';

export { EncodedDeck };

export interface SharedPrimes {
  p: bigint;
  q: bigint;
}

export function randomBytes(n: number): Uint8Array {
  const out = new Uint8Array(n);
  globalThis.crypto.getRandomValues(out);
  return out;
}

export async function generatePrimes(bits: number): Promise<SharedPrimes> {
  const p = await prime(bits);
  let q = p;
  while (q === p) q = await prime(bits);
  return { p, q };
}

/**
 * A new SRA key on the shared primes. The exponent is a random odd number of the primes' size,
 * coprime to phi (mental-poker-toolkit >= 1.0.2 no longer insists on a prime exponent, which made
 * generating 137 keys per player take seconds).
 */
export function generateKey(primes: SharedPrimes): Promise<ShamirRivestAdleman> {
  return generateShamirRivestAdleman({
    bits: primes.p.toString(2).length,
    keys: { p: primes.p, q: primes.q },
  });
}

function isQuadraticResidue(m: bigint, p: bigint): boolean {
  return modPow(m, (p - 1n) / 2n, p) === 1n;
}

/**
 * The plaintext encoding of tile ids 0..count-1: increasing integers >= 2 that are quadratic
 * residues modulo both primes. Deterministic given the primes, so every peer computes the same table.
 */
export function tileEncoding(primes: SharedPrimes, count = 136): bigint[] {
  const out: bigint[] = [];
  for (let m = 2n; out.length < count; m++) {
    if (isQuadraticResidue(m, primes.p) && isQuadraticResidue(m, primes.q)) out.push(m);
  }
  return out;
}

/** Shuffle phase step: encrypt every card with the main key, then shuffle (uniform CSPRNG Fisher–Yates). */
export function encryptAndShuffle(deck: bigint[], mainKey: ShamirRivestAdleman): bigint[] {
  const encrypted = new EncodedDeck(deck).encrypt(mainKey);
  encrypted.shuffle();
  return encrypted.cards;
}

/** Lock phase step: remove the main key and apply one individual key per position. */
export function lockDeck(
  deck: bigint[],
  mainKey: ShamirRivestAdleman,
  individualKeys: ShamirRivestAdleman[],
): bigint[] {
  return new EncodedDeck(deck).decrypt(mainKey).encryptIndividually(individualKeys).cards;
}

export function commitKey(index: number, d: bigint, salt: string): string {
  return bytesToHex(sha256(utf8ToBytes(`ronin:${index}:${d.toString(16)}:${salt}`)));
}

/** A revealed individual decryption key for one deck position. */
export interface KeyShare {
  /** deck position */
  i: number;
  /** decryption exponent, hex */
  d: string;
  /** commitment salt, hex */
  s: string;
}

export function makeShare(index: number, key: ShamirRivestAdleman, salt: string): KeyShare {
  return { i: index, d: key.decryptionKey.d.toString(16), s: salt };
}

export function verifyShare(share: KeyShare, commitment: string | undefined): boolean {
  if (!commitment || !/^[0-9a-f]+$/.test(share.d)) return false;
  return commitKey(share.i, BigInt('0x' + share.d), share.s) === commitment;
}

/** Remove the given key layers from a ciphertext. */
export function decryptWithShares(cipher: bigint, shares: KeyShare[], n: bigint): bigint {
  let x = cipher;
  for (const s of shares) x = modPow(x, BigInt('0x' + s.d), n);
  return x;
}

export function toHex(x: bigint): string {
  return x.toString(16);
}

export function fromHex(s: string): bigint {
  if (!/^[0-9a-f]+$/i.test(s)) throw new Error('bad hex');
  return BigInt('0x' + s);
}

/**
 * Per-hand secret material of one seat. Serializable (all bigints as hex) so it can be stored in
 * sessionStorage and survive a page refresh.
 */
export interface SeatSecrets {
  mainE: string;
  mainD: string;
  /** individual keys: [e, d] hex */
  individual: [string, string][];
  salts: string[];
}

export async function newSeatSecrets(primes: SharedPrimes, count = 136): Promise<SeatSecrets> {
  const main = await generateKey(primes);
  const individual: [string, string][] = [];
  const salts: string[] = [];
  for (let i = 0; i < count; i++) {
    const k = await generateKey(primes);
    individual.push([toHex(k.encryptionKey.e), toHex(k.decryptionKey.d)]);
    salts.push(bytesToHex(randomBytes(12)));
  }
  return { mainE: toHex(main.encryptionKey.e), mainD: toHex(main.decryptionKey.d), individual, salts };
}

export function keyFromHex(primes: SharedPrimes, e: string, d: string): ShamirRivestAdleman {
  const publicKey = new PublicKey(primes.p, primes.q);
  return new ShamirRivestAdleman({
    publicKey,
    encryptionKey: new EncryptionKey(fromHex(e), publicKey.n),
    decryptionKey: new DecryptionKey(fromHex(d), publicKey.n),
  });
}

export function mainKeyOf(primes: SharedPrimes, s: SeatSecrets): ShamirRivestAdleman {
  return keyFromHex(primes, s.mainE, s.mainD);
}

export function individualKeysOf(primes: SharedPrimes, s: SeatSecrets): ShamirRivestAdleman[] {
  return s.individual.map(([e, d]) => keyFromHex(primes, e, d));
}

export function commitmentsOf(s: SeatSecrets): string[] {
  return s.individual.map(([, d], i) => commitKey(i, fromHex(d), s.salts[i]));
}

export function shareOf(s: SeatSecrets, index: number): KeyShare {
  return { i: index, d: s.individual[index][1], s: s.salts[index] };
}
