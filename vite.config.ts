import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'
import os from 'node:os'
import path from 'node:path'

// This project is developed from a network share (Y:\ drive). SMB/network
// filesystems don't support the atomic renames Vite's dependency optimizer
// needs, and often don't emit real fs-change events either — which causes
// "EBUSY: resource busy or locked" and "file watcher error: unknown" on
// Windows. Two workarounds below keep the source on the network drive
// while routing the parts that need real local-disk semantics elsewhere.
//
// https://vite.dev/config/
export default defineConfig({
  plugins: [react()],

  // Move the dependency-optimizer cache onto local disk (outside the
  // network share) so its temp-file renames succeed.
  cacheDir: path.join(os.tmpdir(), 'psg-cmms-vite-cache'),

  server: {
    watch: {
      // Network shares frequently don't emit native change events, so
      // fall back to polling the filesystem instead.
      usePolling: true,
      interval: 300,
    },
  },
})
