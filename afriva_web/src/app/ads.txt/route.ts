import { adsTxt, adsTxtResponse } from "@/lib/ads";

// Authorised Digital Sellers list for the website (Google AdSense), edited in Admin → Settings.
export async function GET() {
  return adsTxtResponse(await adsTxt("ads_txt"));
}
