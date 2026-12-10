import type { PublicManifest } from '../api';
import { SyncTab } from '../components/SyncTab';

interface SyncGuidePageProps {
  manifest: PublicManifest;
}

export function SyncGuidePage({ manifest }: SyncGuidePageProps) {
  return (
    <div className="page-enter">
      <SyncTab manifest={manifest} />
    </div>
  );
}
