#include <stdint.h>
#include <string.h>

#include "api.h"

#define PUBLIC_KEY_BYTES PQCLEAN_MLKEM512_CLEAN_CRYPTO_PUBLICKEYBYTES  //  800
#define SECRET_KEY_BYTES PQCLEAN_MLKEM512_CLEAN_CRYPTO_SECRETKEYBYTES  // 1632
#define CIPHERTEXT_BYTES PQCLEAN_MLKEM512_CLEAN_CRYPTO_CIPHERTEXTBYTES //  768
#define SHARED_BYTES     PQCLEAN_MLKEM512_CLEAN_CRYPTO_BYTES           //   32

// Kept private by each side
static struct {
    uint8_t secret_key[SECRET_KEY_BYTES];
    uint8_t shared_secret[SHARED_BYTES];
} receiver;

static struct {
    uint8_t shared_secret[SHARED_BYTES];
} sender;

// Visible to anyone listening
static struct {
    uint8_t public_key[PUBLIC_KEY_BYTES];
    uint8_t ciphertext[CIPHERTEXT_BYTES];
} network;

// Receiver makes a key pair, keeps the secret key and publishes the public key.
static void publish_public_key(void)
{
    PQCLEAN_MLKEM512_CLEAN_crypto_kem_keypair(network.public_key, receiver.secret_key);
}

// Sender picks a shared secret and locks it with the public key into the ciphertext.
static void send_locked_secret(void)
{
    PQCLEAN_MLKEM512_CLEAN_crypto_kem_enc(network.ciphertext, sender.shared_secret,
    network.public_key);
}

// Receiver unlocks the ciphertext with its secret key.
static void open_locked_secret(void)
{
    PQCLEAN_MLKEM512_CLEAN_crypto_kem_dec(receiver.shared_secret, network.ciphertext,
    receiver.secret_key);
}

int main(void)
{
    publish_public_key();
    send_locked_secret();
    open_locked_secret();

    if (memcmp(receiver.shared_secret, sender.shared_secret, SHARED_BYTES) != 0) {
        return 0;
    }

    const uint8_t *s = receiver.shared_secret;
    return (int)((uint32_t)s[0] | (uint32_t)s[1] << 8 | (uint32_t)s[2] << 16 |
        (uint32_t)s[3] << 24);
}
