extern void *OPENSSL_sk_dup(const void *sk);
__attribute__((visibility("default"))) void *sk_dup(const void *sk) {
    return OPENSSL_sk_dup(sk);
}
