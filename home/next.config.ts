import type { NextConfig } from "next";
import { PHASE_DEVELOPMENT_SERVER } from "next/constants";

const ASSET_PREFIX = "/assets/test_next/home";
const BASE_PATH = "/home";

export default function config(phase: string): NextConfig {
  const isDev = phase === PHASE_DEVELOPMENT_SERVER;
  return {
    output: "export",
    basePath: isDev ? "" : BASE_PATH,
    assetPrefix: isDev ? "" : ASSET_PREFIX,
    env: {
      NEXT_PUBLIC_ASSET_PREFIX: isDev ? "" : ASSET_PREFIX,
    },
    images: {
      unoptimized: true,
    },
  };
}
