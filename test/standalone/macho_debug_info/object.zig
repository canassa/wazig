extern fn object_c(x: c_int) c_int;
var calls: c_int = 0;

fn increment() c_int {
    calls += 1;
    return calls;
}

export fn object(x: c_int) c_int {
    return object_c(x) + increment();
}
