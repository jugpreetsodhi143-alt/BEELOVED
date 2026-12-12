import { createClient } from "@supabase/supabase-js";
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";

const url = process.env.SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const bucket = process.env.SUPABASE_BACKUP_BUCKET || "beeloved-profile-media";
const output = process.env.BACKUP_STORAGE_DIR || "./backup-output/storage";
if (!url || !serviceKey) throw new Error("Missing BEELOVED Supabase backup credentials");

const supabase = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
await mkdir(output, { recursive: true });

async function exportFolder(folder = "") {
  let offset = 0;
  while (true) {
    const { data, error } = await supabase.storage.from(bucket).list(folder, { limit: 1000, offset, sortBy: { column: "name", order: "asc" } });
    if (error) throw new Error(`Storage listing failed for ${folder || "/"}: ${error.message}`);
    if (!data?.length) break;
    for (const item of data) {
      const relative = folder ? `${folder}/${item.name}` : item.name;
      if (!item.id) {
        await exportFolder(relative);
      } else {
        const { data: blob, error: downloadError } = await supabase.storage.from(bucket).download(relative);
        if (downloadError || !blob) throw new Error(`Download failed for ${relative}: ${downloadError?.message || "empty response"}`);
        const target = path.join(output, relative);
        await mkdir(path.dirname(target), { recursive: true });
        await writeFile(target, Buffer.from(await blob.arrayBuffer()));
      }
    }
    if (data.length < 1000) break;
    offset += data.length;
  }
}
await exportFolder();
console.log(`Exported private storage bucket ${bucket} to backup workspace.`);
