export type GoogleTokenSet = {
  accessToken: string;
  refreshToken: string;
  expiresAt: number;
};

export type TokenStore = {
  loadGoogleTokens(userId: string): Promise<GoogleTokenSet>;
  saveGoogleTokens(userId: string, tokens: GoogleTokenSet): Promise<void>;
};
