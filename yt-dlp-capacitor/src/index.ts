import { registerPlugin } from '@capacitor/core';

export interface StartOptions {
  id: string;
  title: string;
  url: string;
  mode: 'cache' | 'download';
  format?: string;
}

export interface YtDlpPlugin {
  prepare(): Promise<{ ready: boolean; error?: string }>;
  start(options: StartOptions): Promise<{ taskId: string }>;
  cancel(options: { taskId: string }): Promise<{ cancelled: boolean }>;
  library(): Promise<{ items: any[] }>;
  remove(options: { id: string; mode?: string }): Promise<{ removed: boolean }>;
  addListener(eventName: 'progress', listenerFunc: (event: any) => void): Promise<{ remove: () => void }>;
  addListener(eventName: 'completed', listenerFunc: (event: any) => void): Promise<{ remove: () => void }>;
}

export const YtDlp = registerPlugin<YtDlpPlugin>('YtDlpPlugin');
