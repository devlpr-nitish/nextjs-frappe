const PREFIX = process.env.NEXT_PUBLIC_ASSET_PREFIX ?? "";
export const publicUrl = (path: string) => `${PREFIX}${path}`;
