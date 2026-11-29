import { useEffect } from 'react'
import { useStaff } from '@/features/auth/use-staff'
import { isAppPrinting, recordPrint } from './print-store'

/**
 * Ctrl+P (or the browser menu) prints the screen, and on the cashier PC the
 * printer driver opens the cash drawer with it. The app's own tickets set a
 * flag while printing; any other print is recorded and alerts the owners.
 */
export function useManualPrintWatch(): void {
  const { activeBranch } = useStaff()
  const branchId = activeBranch?.id

  useEffect(() => {
    if (!branchId) return
    function onBeforePrint() {
      if (!isAppPrinting()) recordPrint({ kind: 'manual', branchId: branchId! })
    }
    window.addEventListener('beforeprint', onBeforePrint)
    return () => window.removeEventListener('beforeprint', onBeforePrint)
  }, [branchId])
}
