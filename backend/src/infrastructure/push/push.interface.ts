export interface PushSendOptions {
  ttlSeconds?: number;
  collapseKey?: string;
  tag?: string;
  channelId?: string;
}

export interface PushJob extends PushSendOptions {
  action: string;
  tokens?: string[];
  title?: string;
  body?: string;
  data?: Record<string, string>;
}
