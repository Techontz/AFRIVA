import { adsTxt, adsTxtResponse } from "@/lib/ads";

// app-ads.txt for the mobile apps (Google AdMob): the store listings point at this site's root.
export async function GET() {
  return adsTxtResponse(await adsTxt("app_ads_txt"));
}
