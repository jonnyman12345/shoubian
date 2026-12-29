import { invoke } from "@tauri-apps/api/core";
import { save } from "@tauri-apps/plugin-dialog";
import { isAndroid } from "./platform";

export async function saveBytes(
  bytes: Uint8Array,
  defaultName: string,
  filters?: { name: string; extensions: string[] }[]
): Promise<string | null> {
  if (isAndroid) {
    return await invoke<string>("save_to_downloads", {
      filename: defaultName,
      contents: Array.from(bytes),
    });
  }
  const path = await save({
    defaultPath: defaultName,
    filters: filters as any,
  });
  if (!path) return null;
  await invoke("write_file", { path, contents: Array.from(bytes) });
  return path;
}

export function bytesToBase64(bytes: Uint8Array): string {
  let s = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    s += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(s);
}

export async function dataUrlToBytes(dataUrl: string): Promise<Uint8Array> {
  const res = await fetch(dataUrl);
  return new Uint8Array(await res.arrayBuffer());
}
