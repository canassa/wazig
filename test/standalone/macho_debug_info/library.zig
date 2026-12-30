extern fn library_c(x: c_int) c_int;
var calls: c_int = 0;

export fn library(x: c_int) c_int {
    calls += 1;
    return library_c(x) + calls;
}
