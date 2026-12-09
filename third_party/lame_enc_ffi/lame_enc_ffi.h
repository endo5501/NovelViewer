#ifndef LAME_ENC_FFI_H
#define LAME_ENC_FFI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifdef _WIN32
#  define LAME_ENC_API __declspec(dllexport)
#else
#  define LAME_ENC_API __attribute__((visibility("default")))
#endif

// Initialize the MP3 encoder.
// Returns 0 on success, -1 on error.
LAME_ENC_API int lame_enc_init(int sample_rate, int num_channels, int bitrate_kbps);

// Encode PCM samples to MP3.
// pcm: interleaved int16 PCM data (for mono, just sequential samples).
// num_samples: number of samples per channel.
// mp3_buf: output buffer for encoded MP3 data.
// mp3_buf_size: size of the output buffer in bytes.
// Returns number of bytes written to mp3_buf, or negative on error.
LAME_ENC_API int lame_enc_encode(const int16_t* pcm, int num_samples,
                                  uint8_t* mp3_buf, int mp3_buf_size);

// Flush remaining MP3 data from the encoder.
// mp3_buf should be at least 7200 bytes.
// Returns number of bytes written to mp3_buf, or negative on error.
LAME_ENC_API int lame_enc_flush(uint8_t* mp3_buf, int mp3_buf_size);

// Close the encoder and free resources.
LAME_ENC_API void lame_enc_close(void);

// Decode a whole MP3 file held in memory to 16-bit PCM.
// mp3 / mp3_size: the file's bytes. A leading ID3v2 tag and a trailing ID3v1
// tag are skipped.
// On success returns 0 and sets *pcm to a buffer of *num_frames frames, each
// holding *num_channels interleaved samples, which the caller frees with
// lame_enc_free_pcm(). On failure returns a negative value, sets *pcm to NULL
// and writes the reason, NUL-terminated, to error (error_size bytes).
// Independent of the encoder above. Calls are serialized internally, since
// mpglib decodes through a static buffer.
LAME_ENC_API int lame_enc_decode_mp3(const uint8_t* mp3, size_t mp3_size,
                                     int16_t** pcm, size_t* num_frames,
                                     int* sample_rate, int* num_channels,
                                     char* error, size_t error_size);

// Free a buffer returned by lame_enc_decode_mp3(). NULL is ignored.
LAME_ENC_API void lame_enc_free_pcm(int16_t* pcm);

#ifdef __cplusplus
}
#endif

#endif // LAME_ENC_FFI_H
