import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "BEELOVED Admin",
  description: "Private BEELOVED operations console",
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return <html lang="en"><body style={{ margin: 0, fontFamily: "Arial, sans-serif", background: "#fff9f7", color: "#30202a" }}>{children}</body></html>;
}
