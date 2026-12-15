import { createRemoteJWKSet, jwtVerify } from 'jose';

export function createSessionVerifier(issuer, keys = createRemoteJWKSet(
  new URL('/.well-known/jwks.json', issuer),
)) {
  return async (token) => {
    const { payload } = await jwtVerify(token, keys, {
      issuer,
      algorithms: ['RS256'],
      requiredClaims: ['sub', 'sid', 'exp'],
    });
    if (typeof payload.sid !== 'string' || !payload.sid.startsWith('sess_') ||
        typeof payload.sub !== 'string' || !/^user_[a-zA-Z0-9]+$/.test(payload.sub) ||
        (payload.sts !== undefined && payload.sts !== 'active')) {
      throw new Error('Invalid Clerk session');
    }
    return { user: payload.sub, expiresAt: payload.exp * 1000 };
  };
}
