import ctypes, json
lib = ctypes.CDLL("./libpricing.so")
lib.nimql_query.restype = ctypes.c_void_p
lib.nimql_query.argtypes = [ctypes.c_char_p]
lib.nimql_free.argtypes = [ctypes.c_void_p]

def query(goal):
    p = lib.nimql_query(goal.encode())
    if not p:
        return None
    text = ctypes.cast(p, ctypes.c_char_p).value.decode()
    lib.nimql_free(p)
    return json.loads(text)

lib.nimql_initialize()
for product in ("book", "ebook", "course"):
    for age in (8, 40, 70):
        r = query(f"price({product}, {age}, P)")
        print(f"{product:7} age {age:2}: {r['P']:6.2f}")
