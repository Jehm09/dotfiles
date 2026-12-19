pragma Singleton
import Quickshell
import qs.common

// Páginas de Settings que todavía viven en el shell de end-4: se abren con su propio script
// (por IPC si ese shell corre; si no, como ventana aparte). Se va vaciando a medida que se migran.
Singleton {
    readonly property string script: Paths.home + "/.config/quickshell/ii/scripts/settings/open.sh"
    function open(page) { Quickshell.execDetached([script, page ?? ""]); }
}
