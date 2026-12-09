#include "lame_enc_ffi.h"
#include "lame.h"

static lame_global_flags *gfp = NULL;

LAME_ENC_API int lame_enc_init(int sample_rate, int num_channels, int bitrate_kbps) {
    if (gfp != NULL) {
        lame_close(gfp);
        gfp = NULL;
    }

    gfp = lame_init();
    if (gfp == NULL) {
        return -1;
    }

    lame_set_in_samplerate(gfp, sample_rate);
    lame_set_num_channels(gfp, num_channels);
    lame_set_brate(gfp, bitrate_kbps);
    lame_set_mode(gfp, num_channels == 1 ? MONO : JOINT_STEREO);
    lame_set_quality(gfp, 5); /* 0=best, 9=fastest. 5 is good default. */
    lame_set_write_id3tag_automatic(gfp, 0);

    if (lame_init_params(gfp) < 0) {
        lame_close(gfp);
        gfp = NULL;
        return -1;
    }

    return 0;
}

LAME_ENC_API int lame_enc_encode(const int16_t* pcm, int num_samples,
                                  uint8_t* mp3_buf, int mp3_buf_size) {
    if (gfp == NULL || pcm == NULL || mp3_buf == NULL) {
        return -1;
    }

    return lame_encode_buffer(gfp, pcm, pcm, num_samples, mp3_buf, mp3_buf_size);
}

LAME_ENC_API int lame_enc_flush(uint8_t* mp3_buf, int mp3_buf_size) {
    if (gfp == NULL || mp3_buf == NULL) {
        return -1;
    }

    return lame_encode_flush(gfp, mp3_buf, mp3_buf_size);
}

LAME_ENC_API void lame_enc_close(void) {
    if (gfp != NULL) {
        lame_close(gfp);
        gfp = NULL;
    }
}

/* ---- MP3 decoding (mpglib) ---------------------------------------------- */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#  include <windows.h>
static SRWLOCK decode_lock = SRWLOCK_INIT;
#  define DECODE_LOCK() AcquireSRWLockExclusive(&decode_lock)
#  define DECODE_UNLOCK() ReleaseSRWLockExclusive(&decode_lock)
#else
#  include <pthread.h>
static pthread_mutex_t decode_lock = PTHREAD_MUTEX_INITIALIZER;
#  define DECODE_LOCK() pthread_mutex_lock(&decode_lock)
#  define DECODE_UNLOCK() pthread_mutex_unlock(&decode_lock)
#endif

/* Bytes handed to mpglib per call, and samples it may return per channel for
 * one frame (1,152 for MPEG-1 Layer III; more room costs nothing). */
#define DECODE_CHUNK 4096
/* Calls in a row that may return 0 while mpglib still makes progress: one
 * for a skipped Xing frame, one for the first header parsed, and one more to
 * be sure it is empty. */
#define DRAIN_IDLE_MAX 3
#define DECODE_FRAME_MAX 4608

static void set_error(char* error, size_t error_size, const char* message) {
    if (error == NULL || error_size == 0) return;
    snprintf(error, error_size, "%s", message);
}

/* Length of a leading ID3v2 tag, header and optional footer included, or 0. */
static size_t id3v2_length(const uint8_t* data, size_t size) {
    if (size < 10 || memcmp(data, "ID3", 3) != 0) return 0;
    for (int i = 6; i < 10; i++) {
        if (data[i] & 0x80) return 0; /* not a synchsafe size */
    }
    size_t body = ((size_t)data[6] << 21) | ((size_t)data[7] << 14) |
                  ((size_t)data[8] << 7) | (size_t)data[9];
    size_t total = 10 + body + ((data[5] & 0x10) ? 10 : 0);
    return total > size ? size : total;
}

typedef struct {
    int16_t* data;
    size_t frames;
    size_t capacity; /* in frames */
    int channels;
} pcm_buffer;

static int append_frames(pcm_buffer* out, const short* left,
                         const short* right, int count) {
    if (out->frames + (size_t)count > out->capacity) {
        size_t capacity = out->capacity ? out->capacity * 2 : 65536;
        while (capacity < out->frames + (size_t)count) capacity *= 2;
        int16_t* grown = (int16_t*)realloc(
            out->data, capacity * (size_t)out->channels * sizeof(int16_t));
        if (grown == NULL) return -1;
        out->data = grown;
        out->capacity = capacity;
    }
    int16_t* dst = out->data + out->frames * (size_t)out->channels;
    for (int i = 0; i < count; i++) {
        if (out->channels == 2) {
            dst[2 * i] = left[i];
            dst[2 * i + 1] = right[i];
        } else {
            dst[i] = left[i];
        }
    }
    out->frames += (size_t)count;
    return 0;
}

static int decode_locked(const uint8_t* mp3, size_t mp3_size, pcm_buffer* out,
                         int* sample_rate, char* error, size_t error_size) {
    size_t start = id3v2_length(mp3, mp3_size);
    size_t end = mp3_size;
    if (end - start >= 128 && memcmp(mp3 + end - 128, "TAG", 3) == 0) {
        end -= 128;
    }

    hip_t hip = hip_decode_init();
    if (hip == NULL) {
        set_error(error, error_size, "the MP3 decoder could not be created");
        return -1;
    }

    static short left[DECODE_FRAME_MAX];
    static short right[DECODE_FRAME_MAX];
    unsigned char chunk[DECODE_CHUNK];
    mp3data_struct info;
    memset(&info, 0, sizeof(info));
    int status = 0;

    for (size_t pos = start; pos < end && status == 0;) {
        size_t len = end - pos < DECODE_CHUNK ? end - pos : DECODE_CHUNK;
        memcpy(chunk, mp3 + pos, len);
        pos += len;
        /* The first call takes the new bytes; the next ones, with no bytes,
         * drain the frames mpglib has buffered. */
        int n = hip_decode1_headers(hip, chunk, len, left, right, &info);
        while (n > 0) {
            if (out->channels == 0) {
                out->channels = info.stereo == 2 ? 2 : 1;
                *sample_rate = info.samplerate;
            }
            if (append_frames(out, left, right, n) != 0) {
                set_error(error, error_size, "out of memory");
                status = -1;
                break;
            }
            n = hip_decode1_headers(hip, chunk, 0, left, right, &info);
        }
        if (n < 0 && status == 0) {
            set_error(error, error_size, "the MP3 data is corrupt");
            status = -1;
        }
    }
    /* A 0 above does not mean mpglib holds no complete frame: it may keep
     * several until it sees the end of the input. Once every byte has been
     * given, drain it until it has nothing left, as LAME's own frontend does
     * at the end of a file.
     *
     * A 0 here does not mean that either. mpglib returns 0 without decoding
     * when it skips a Xing frame, and when it parses the first header, so a
     * file short enough to be given in one chunk reaches its first frame only
     * on the third call. A run of DRAIN_IDLE_MAX zeros means it is empty. */
    int idle = 0;
    while (status == 0 && idle < DRAIN_IDLE_MAX) {
        int n = hip_decode1_headers(hip, chunk, 0, left, right, &info);
        if (n < 0) break;
        if (n == 0) {
            idle++;
            continue;
        }
        idle = 0;
        if (out->channels == 0) {
            out->channels = info.stereo == 2 ? 2 : 1;
            *sample_rate = info.samplerate;
        }
        if (append_frames(out, left, right, n) != 0) {
            set_error(error, error_size, "out of memory");
            status = -1;
        }
    }
    hip_decode_exit(hip);

    if (status == 0 && out->frames == 0) {
        set_error(error, error_size, "no MP3 frame was found");
        status = -1;
    }
    return status;
}

LAME_ENC_API int lame_enc_decode_mp3(const uint8_t* mp3, size_t mp3_size,
                                     int16_t** pcm, size_t* num_frames,
                                     int* sample_rate, int* num_channels,
                                     char* error, size_t error_size) {
    if (pcm != NULL) *pcm = NULL;
    if (mp3 == NULL || pcm == NULL || num_frames == NULL ||
        sample_rate == NULL || num_channels == NULL) {
        set_error(error, error_size, "invalid argument");
        return -1;
    }
    if (mp3_size == 0) {
        set_error(error, error_size, "the file is empty");
        return -1;
    }

    pcm_buffer out = {NULL, 0, 0, 0};
    int rate = 0;
    DECODE_LOCK();
    int status = decode_locked(mp3, mp3_size, &out, &rate, error, error_size);
    DECODE_UNLOCK();

    if (status != 0) {
        free(out.data);
        return status;
    }
    *pcm = out.data;
    *num_frames = out.frames;
    *sample_rate = rate;
    *num_channels = out.channels;
    return 0;
}

LAME_ENC_API void lame_enc_free_pcm(int16_t* pcm) { free(pcm); }
