import type { Metadata } from "next";
import AboutPanel from "./about-panel";

export const metadata: Metadata = {
  title: "About SU-IFMS | Soran University",
  description: "About the Soran University Integrated Financial Management System and its creator.",
};

export default function AboutPage() {
  return <AboutPanel />;
}
