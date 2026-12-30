package imagestore

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"math"
	"os"
	"path/filepath"

	v1 "github.com/google/go-containerregistry/pkg/v1"
)

func blobName(descriptor v1.Descriptor) (string, error) {
	digest := descriptor.Digest.String()
	if _, err := v1.NewHash(digest); err != nil || descriptor.Digest.Algorithm != "sha256" {
		return "", fmt.Errorf("unsupported blob digest %q", digest)
	}
	if descriptor.Size < 0 || descriptor.Size == math.MaxInt64 {
		return "", fmt.Errorf("invalid size %d for %s", descriptor.Size, digest)
	}
	return filepath.Join("blobs", "sha256", descriptor.Digest.Hex), nil
}

func checkBytes(descriptor v1.Descriptor, data []byte) error {
	digest := sha256.Sum256(data)
	if int64(len(data)) != descriptor.Size || descriptor.Digest.Algorithm != "sha256" ||
		hex.EncodeToString(digest[:]) != descriptor.Digest.Hex {
		return fmt.Errorf("size or digest mismatch for %s", descriptor.Digest)
	}
	return nil
}

type contextReader struct {
	ctx context.Context
	io.Reader
}

func (r contextReader) Read(p []byte) (int, error) {
	if err := r.ctx.Err(); err != nil {
		return 0, err
	}
	return r.Reader.Read(p)
}

func copyVerified(ctx context.Context, desc v1.Descriptor, out io.Writer, in io.Reader) error {
	hash := sha256.New()
	n, err := io.Copy(io.MultiWriter(out, hash), io.LimitReader(contextReader{ctx, in}, desc.Size+1))
	if err != nil {
		return err
	}
	if n != desc.Size || hex.EncodeToString(hash.Sum(nil)) != desc.Digest.Hex {
		return fmt.Errorf("size or digest mismatch for %s", desc.Digest)
	}
	return nil
}

func (s Store) ensureBlob(ctx context.Context, desc v1.Descriptor, open func() (io.ReadCloser, error)) error {
	blob, err := blobName(desc)
	if err != nil {
		return err
	}
	path := filepath.Join(s.Path, blob)
	if file, openErr := os.Open(path); openErr == nil {
		err = copyVerified(ctx, desc, io.Discard, file)
		file.Close()
		if err == nil {
			return nil
		}
	} else {
		err = openErr
	}
	if open == nil || ctx.Err() != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	reader, err := open()
	if err != nil {
		return err
	}
	defer reader.Close()
	return writeAtomic(path, func(w io.Writer) error {
		return copyVerified(ctx, desc, w, reader)
	})
}

func writeAtomic(path string, write func(io.Writer) error) error {
	parent := filepath.Dir(path)
	file, err := os.CreateTemp(parent, ".ark-write-")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())
	if err := write(file); err != nil {
		file.Close()
		return err
	}
	if err := file.Sync(); err != nil {
		file.Close()
		return err
	}
	if err := file.Close(); err != nil {
		return err
	}
	if err := os.Rename(file.Name(), path); err != nil {
		return err
	}
	dir, err := os.Open(parent)
	if err != nil {
		return err
	}
	defer dir.Close()
	return dir.Sync()
}
