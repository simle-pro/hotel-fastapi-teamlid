import { Suspense } from "react";

import { HotelView } from "./HotelView";

export default function HotelPage() {
  return (
    <Suspense>
      <HotelView />
    </Suspense>
  );
}
