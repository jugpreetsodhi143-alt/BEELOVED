import { NextRequest, NextResponse } from 'next/server';

export const dynamic = 'force-dynamic';

// Spotify redirects to this HTTPS URL. Forward only the expected OAuth
// response fields to the app's fixed custom URI; never accept a target URL.
export function GET(request: NextRequest) {
  const incoming = request.nextUrl.searchParams;
  const callback = new URL('com.beeloved.beeloved://spotify-callback');
  for (const key of ['code', 'state', 'error']) {
    const value = incoming.get(key);
    if (value) callback.searchParams.set(key, value);
  }
  return NextResponse.redirect(callback, { status: 302 });
}
