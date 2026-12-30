export interface PaperPalette {
  isDark: boolean;
  paper: string;
  paper2: string;
  card: string;
  sheet: string;
  ink: string;
  ink2: string;
  mute: string;
  faint: string;
  hair: string;
  hair2: string;
  accent: string;
  accentInk: string;
  signal: string;
  good: string;
  warn: string;
  routeDefault: string;
  routeAi: string;
  routeMedia: string;
  routeDev: string;
  routeDirect: string;
}

export const PAPER_LIGHT: PaperPalette = {
  isDark: false,
  paper: '#F6F4EF',
  paper2: '#EFECE5',
  card: '#FBFAF7',
  sheet: '#FDFCF9',
  ink: '#151413',
  ink2: '#3B3936',
  mute: '#8B877E',
  faint: '#C2BDB2',
  hair: '#1C151413',
  hair2: '#0F151413',
  accent: '#DDFB4C',
  accentInk: '#151413',
  signal: '#E2462B',
  good: '#2C9A5A',
  warn: '#CF8A12',
  routeDefault: '#2F5BEA',
  routeAi: '#7A4DE0',
  routeMedia: '#E0457B',
  routeDev: '#0E9DB1',
  routeDirect: '#9A968C'
};

export const PAPER_DARK: PaperPalette = {
  isDark: true,
  paper: '#171615',
  paper2: '#1C1B1A',
  card: '#201F1D',
  sheet: '#242321',
  ink: '#F3F1EC',
  ink2: '#CFCCC5',
  mute: '#8E8A82',
  faint: '#4D4A45',
  hair: '#1CF4F3EE',
  hair2: '#0FF4F3EE',
  accent: '#DDFB4C',
  accentInk: '#151413',
  signal: '#FF5A3C',
  good: '#3FC07A',
  warn: '#F0A630',
  routeDefault: '#5B80FF',
  routeAi: '#9A74FF',
  routeMedia: '#FF5F93',
  routeDev: '#22C3D6',
  routeDirect: '#77736B'
};

export function getPaperPalette(isDark: boolean): PaperPalette {
  return isDark ? PAPER_DARK : PAPER_LIGHT;
}

export function getRouteAccent(groupName: string, pal: PaperPalette): string {
  const lower = groupName.toLowerCase();
  if (lower.includes('ai') || lower.includes('openai') || lower.includes('gpt') || lower.includes('claude')) {
    return pal.routeAi;
  }
  if (lower.includes('media') || lower.includes('netflix') || lower.includes('youtube') || lower.includes('stream') || lower.includes('流媒体')) {
    return pal.routeMedia;
  }
  if (lower.includes('dev') || lower.includes('github') || lower.includes('code') || lower.includes('开发')) {
    return pal.routeDev;
  }
  if (lower.includes('direct') || lower.includes('直连')) {
    return pal.routeDirect;
  }
  return pal.routeDefault;
}
