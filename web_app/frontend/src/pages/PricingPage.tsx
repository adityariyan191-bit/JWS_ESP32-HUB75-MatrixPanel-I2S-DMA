import type { JwsModuleAddon, JwsPackageItem } from '@jws/shared';
import { PricingTab } from '../components/PricingTab';

interface PricingPageProps {
  packages: JwsPackageItem[];
  modules: JwsModuleAddon[];
}

export function PricingPage({ packages, modules }: PricingPageProps) {
  return (
    <div className="page-enter">
      <PricingTab packages={packages} modules={modules} />
    </div>
  );
}
