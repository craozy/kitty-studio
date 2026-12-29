pragma Singleton
import QtQuick

// Interface text. The code uses the English words, which double as the keys
// for other languages, so a missing translation shows in English.
QtObject {
    // "es" or "en" when the user picked one; "" follows the system.
    property string chosen: ""
    readonly property bool spanish: (chosen !== "" ? chosen : Qt.locale().name).startsWith("es")

    function t(text) { return spanish && es[text] !== undefined ? es[text] : text }

    readonly property var es: ({
        "Disk space is running low": "Queda poco espacio en disco",
        "Invalid value": "Valor no válido",
        "Already recording": "Ya se está grabando",
        "There is no recording in progress": "No hay ninguna grabación en curso",
        "No sound": "Sin sonido",
        "System default": "Predeterminado del sistema",
        " (disconnected)": " (desconectado)",
        "Saved: ": "Guardado: ",
        "The recording stopped: ": "La grabación se detuvo: ",
        "The camera cannot be shown": "No se puede ver la cámara",
        "Opening the camera": "Abriendo la cámara",
        "Scripts": "Guiones",
        "New": "Nuevo",
        "Edit": "Editar",
        "Brightness": "Brillo",
        "Contrast": "Contraste",
        "Saturation": "Saturación",
        "Sharpness": "Nitidez",
        "Lock exposure": "Bloquear exposición",
        "Lock white balance": "Bloquear balance de blancos",
        "Background": "Fondo",
        "Blur": "Desenfocar",
        "Strength": "Intensidad",
        "Change picture": "Cambiar imagen",
        "Framings": "Encuadres",
        "Save framing": "Guardar encuadre",
        "Framing ": "Encuadre ",
        "Resolution (after recording)": "Resolución (al terminar de grabar)",
        "Resolution": "Resolución",
        "Microphone (after recording)": "Micrófono (al terminar de grabar)",
        "Microphone": "Micrófono",
        "Loading the speech model": "Cargando el modelo de voz",
        "Listening": "Escuchando",
        "Follows your reading with the microphone": "Sigue tu lectura con el micrófono",
        "Recording, ": "Grabando, ",
        " free": " libres",
        "Photo": "Foto",
        "Background picture": "Imagen de fondo",
        "Script saved": "Guion guardado",
        "Stop": "Detener",
        "Record": "Grabar",
        "Script title": "Título del guion",
        "One paragraph per line. Use # for headings.": "Un párrafo por línea. Usa # para los títulos.",
        "Save": "Guardar",
        "Discard changes": "Descartar cambios",
        "Close": "Cerrar",
        "Picture settings": "Imagen",
        "Picture": "Imagen",
        "Normal": "Normal",
        "Pictures": "Imágenes",
        "Zoom": "Zoom"
    })
}
