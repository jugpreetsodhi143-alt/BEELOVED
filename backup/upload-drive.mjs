import { google } from "googleapis";
import { createReadStream } from "node:fs";
import path from "node:path";

const { GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, GOOGLE_REFRESH_TOKEN, BACKUP_FILE } = process.env;
if (!GOOGLE_CLIENT_ID || !GOOGLE_CLIENT_SECRET || !GOOGLE_REFRESH_TOKEN || !BACKUP_FILE) {
  throw new Error("Missing Google Drive OAuth credentials or encrypted backup file");
}
const auth = new google.auth.OAuth2(GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET);
auth.setCredentials({ refresh_token: GOOGLE_REFRESH_TOKEN });
const drive = google.drive({ version: "v3", auth });
const folderName = "BEELOVED-Encrypted-Backups";

const found = await drive.files.list({
  q: `name = '${folderName}' and mimeType = 'application/vnd.google-apps.folder' and trashed = false`,
  fields: "files(id,name)", pageSize: 10,
});
let folderId = found.data.files?.[0]?.id;
if (!folderId) {
  const created = await drive.files.create({
    requestBody: { name: folderName, mimeType: "application/vnd.google-apps.folder" },
    fields: "id",
  });
  folderId = created.data.id;
}
if (!folderId) throw new Error("Could not create or locate the Google Drive backup folder");

const fileName = `beeloved-backup-${new Date().toISOString().replace(/[:.]/g, "-")}.gpg`;
await drive.files.create({
  requestBody: { name: fileName, parents: [folderId] },
  media: { mimeType: "application/octet-stream", body: createReadStream(path.resolve(BACKUP_FILE)) },
  fields: "id,name",
});
console.log("Encrypted BEELOVED backup uploaded to Google Drive.");

// Keep the most recent 30 days of backups in the dedicated folder.
const cutoff = Date.now() - 30 * 24 * 60 * 60 * 1000;
const listing = await drive.files.list({
  q: `'${folderId}' in parents and trashed = false`,
  fields: "files(id,name,createdTime)", pageSize: 1000,
});
for (const file of listing.data.files ?? []) {
  if (file.id && file.createdTime && Date.parse(file.createdTime) < cutoff) {
    await drive.files.delete({ fileId: file.id });
  }
}
