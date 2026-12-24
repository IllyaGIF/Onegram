from onegram import objc, sdk_ui


def cell_metrics():
    if not sdk_ui.port().available():
        return {}
    value = objc.ObjCClass('OGPluginCellMetrics').send('snapshot')
    data = objc.to_python(value)
    if not isinstance(data, dict):
        return {}
    return {str(key): {'samples': int(item['samples']),
                       'average_ms': round(float(item['average_ms']), 2),
                       'peak_ms': round(float(item['peak_ms']), 2)}
            for key, item in data.items() if isinstance(item, dict)}


def clear_cell_metrics():
    if sdk_ui.port().available():
        objc.ObjCClass('OGPluginCellMetrics').send('clear')
