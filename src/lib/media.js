// Pictures and working videos of offerings (v0.17, Rules R32), kept in the public Supabase Storage bucket
// "offering-media". Only the Superadmin can add or remove files; anyone who can see the offering can view them.
import { supabase } from './supabase.js';

export const MEDIA_BUCKET = 'offering-media';
export const MAX_PICTURES = 8;
export const PICTURE_TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };
export const VIDEO_TYPES = { 'video/mp4': 'mp4', 'video/webm': 'webm' };
export const MAX_PICTURE_MB = 5;
export const MAX_VIDEO_MB = 50;

export const mediaUrl = (path) => (path ? supabase.storage.from(MEDIA_BUCKET).getPublicUrl(path).data.publicUrl : '');
const rand = () => (crypto.randomUUID?.() || `${Date.now()}${Math.random()}`).replace(/[^a-z0-9]/gi, '').slice(0, 20);
export const newMediaFolder = () => rand().toLowerCase();

// Upload one file into the offering's folder and give back its path. Checks the kind and size first.
export async function uploadMedia(folder, file, kind) {
  const types = kind === 'video' ? VIDEO_TYPES : PICTURE_TYPES;
  const ext = types[file.type];
  if (!ext) throw new Error(kind === 'video' ? 'Choose an MP4 or WebM video.' : 'Choose a JPG, PNG or WebP picture.');
  const max = (kind === 'video' ? MAX_VIDEO_MB : MAX_PICTURE_MB) * 1024 * 1024;
  if (file.size > max) throw new Error(kind === 'video' ? `The video is over ${MAX_VIDEO_MB} MB. Use a shorter or smaller one.` : `The picture is over ${MAX_PICTURE_MB} MB.`);
  const path = `offerings/${String(folder).toLowerCase()}/${kind === 'video' ? 'video' : 'pic'}-${rand()}.${ext}`;
  const { error } = await supabase.storage.from(MEDIA_BUCKET).upload(path, file, { contentType: file.type, upsert: false, cacheControl: '31536000' });
  if (error) throw new Error(/bucket not found|row-level security|policy/i.test(error.message) ? 'Uploads open after Jaipur Technology’s next database update.' : error.message);
  return path;
}

export async function removeMedia(paths) {
  const list = (paths || []).filter(Boolean);
  if (!list.length) return;
  await supabase.storage.from(MEDIA_BUCKET).remove(list).catch(() => {});
}
