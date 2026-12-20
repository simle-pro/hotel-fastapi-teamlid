import { Suspense } from "react";

import { HomeView } from "./HomeView";

export default function HomePage() {
  // useSearchParams в HomeView требует Suspense-границы.
  return (
    <Suspense>
      <HomeView />
    </Suspense>
  );
}
