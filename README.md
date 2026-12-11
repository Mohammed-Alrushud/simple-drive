# Simple Drive

A small object storage API built with Ruby on Rails. Clients store and retrieve
blobs by id through one API. The bytes can live in any of four backends:

| Backend    | `STORAGE_BACKEND` | How it talks to storage                                      |
|------------|-------------------|--------------------------------------------------------------|
| S3         | `s3`              | `Net::HTTP` plus a hand-written AWS Signature V4 signer. No S3 library. |
| Database   | `database`        | A `blob_contents` table, separate from the metadata table    |
| Local disk | `local`           | Files under a configured folder                              |
| FTP        | `ftp`             | `net-ftp`                                                    |

## Quick start

The only requirement is Docker. One command starts the API with PostgreSQL,
[RustFS](https://github.com/rustfs/rustfs) (an open-source S3-compatible
server) and an FTP server:

```bash
docker compose up --build
```

The API listens on `http://localhost:3000`. For local use, the token
`dev-token-change-me` is set up for you. Setting `API_TOKEN` adds another
token; existing ones keep working until the database volume is removed
(`docker compose down -v`). Real tokens are generated, see [Tokens](#tokens).

In a second terminal:

```bash
# Store a blob
curl -X POST http://localhost:3000/v1/blobs \
  -H "Authorization: Bearer dev-token-change-me" \
  -H "Content-Type: application/json" \
  -d '{"id": "any_valid_string_or_identifier", "data": "SGVsbG8gU2ltcGxlIFN0b3JhZ2UgV29ybGQh"}'

# Retrieve it
curl http://localhost:3000/v1/blobs/any_valid_string_or_identifier \
  -H "Authorization: Bearer dev-token-change-me"
```

```json
{
  "id": "any_valid_string_or_identifier",
  "data": "SGVsbG8gU2ltcGxlIFN0b3JhZ2UgV29ybGQh",
  "size": "27",
  "created_at": "2026-12-06T21:37:55Z"
}
```

To use another backend, set `STORAGE_BACKEND` before starting:

```bash
STORAGE_BACKEND=s3 docker compose up --build                # bash
$env:STORAGE_BACKEND="s3"; docker compose up --build        # PowerShell
```

An unknown name (e.g. `S3` instead of `s3`) stops the app at startup with an
error that lists the valid names. So does a missing setting that the chosen
backend needs (e.g. `S3_BUCKET` for `s3`).

The RustFS console is at http://localhost:9001 (`drive-access-key` /
`drive-secret-key`), where you can see the stored objects. On startup the stack
runs `bin/rails s3:create_bucket`, which creates the bucket with a signed
`CreateBucket` request.

## Running the tests

```bash
docker compose run --rm test
```

This runs the whole RSpec suite. That includes the S3 and FTP adapters against
real S3 (RustFS) and FTP servers, not only mocks. RustFS rejects requests
whose signature is wrong, so these tests also prove the signer works. The same command runs on GitHub
Actions for every push.

The real-server tests run only when `S3_INTEGRATION` and `FTP_INTEGRATION` are
set, which the `test` service does. If you run `bundle exec rspec` outside
Docker, set both (plus the `S3_*` and `FTP_*` settings below) to include them;
otherwise they are skipped and only the mocked tests run.

## API

All requests need `Authorization: Bearer <token>`.

### `POST /v1/blobs`

```json
{ "id": "any_valid_string_or_identifier", "data": "<Base64>" }
```

| Status | When |
|--------|------|
| 201    | Stored. The body has `id`, `size` and `created_at`. |
| 400    | The body is not valid JSON |
| 401    | Missing or invalid token |
| 409    | A blob with this `id` already exists |
| 422    | `id` missing, not a string, longer than 1024 characters or containing a NUL character; `data` missing or not valid Base64 |
| 500    | Storage settings are missing or wrong. Nothing is saved. |
| 502    | The storage backend failed or didn't answer in time. Nothing is saved. |

Send the body as JSON with `Content-Type: application/json`. `data` must be
standard Base64 (RFC 4648, with padding). Anything else is rejected, as the
spec asks.

### `GET /v1/blobs/<id>`

Returns `id`, `data` (Base64), `size` (bytes) and `created_at` (UTC, ISO 8601),
in the shape shown in the spec. `size` is a string, as in the spec's example.
Ids may contain slashes (`/v1/blobs/folder/file.txt`). Characters that are not
safe in a URL must be percent-encoded. URLs treat a leading slash, a trailing
slash or `//` as path separators, so in ids like `/home/john/a.txt` or `dir/`
send those slashes as `%2F` (`/v1/blobs/%2Fhome%2Fjohn%2Fa.txt`). Encoding the
whole id always works.

| Status | When |
|--------|------|
| 200    | Found |
| 401    | Missing or invalid token |
| 404    | No blob with this `id` |
| 500    | Metadata exists but the data is missing or fails its checksum, or the settings for the backend that holds the blob are missing (e.g. `S3_BUCKET` removed after blobs were stored in S3) |
| 502    | The storage backend failed or didn't answer in time |

Any other path or method returns `404 {"error": "Not found"}`, also only with
a valid token. Errors never include stack traces.

## Configuration

All settings are environment variables.

| Variable | Used by | Meaning |
|----------|---------|---------|
| `STORAGE_BACKEND` | all | `local` (default), `database`, `s3` or `ftp`: where new blobs go |
| `LOCAL_STORAGE_PATH` | local | Required. Folder to store files in, e.g. `/home/john/server_storage` |
| `S3_ENDPOINT` | s3 | e.g. `http://s3:9000`. Defaults to AWS for `S3_REGION`. |
| `S3_BUCKET` | s3 | Bucket name. `bin/rails s3:create_bucket` creates it. |
| `S3_REGION` | s3 | Defaults to `us-east-1` |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | s3 | Credentials |
| `S3_FORCE_PATH_STYLE` | s3 | `true` for `endpoint/bucket/key` (RustFS, MinIO). Default `false`: `bucket.endpoint/key` (AWS) |
| `FTP_HOST`, `FTP_PORT`, `FTP_USER`, `FTP_PASSWORD` | ftp | Server and login (port defaults to 21) |
| `FTP_ROOT` | ftp | Folder on the server to store blobs in (default `/`) |
| `FTP_PASSIVE` | ftp | Passive mode, default `true` |
| `DATABASE_HOST`, `DATABASE_PORT`, `DATABASE_USERNAME`, `DATABASE_PASSWORD` | app | PostgreSQL connection (or `DATABASE_URL`) |
| `API_TOKEN` | setup | If set, `db:seed` adds this token (handy for local use). It doesn't remove older tokens. |

### Tokens

Tokens are random strings with an `sd_` prefix. Only their SHA-256 digest is
stored, so a copy of the database contains no usable tokens. Create one with:

```bash
docker compose exec app bin/rails "api_tokens:create[my-client]"
```

The token is printed once.

## Design

```
HTTP ──> V1::BlobsController ──> BlobStore ──> Storage::Adapter
          (auth, params,         (Base64,        ├── LocalAdapter
           JSON shape)            metadata,      ├── DatabaseAdapter
                                  checksums)     ├── S3Adapter ──> S3Signer (SigV4)
                                                 └── FtpAdapter
```

- **One interface, many backends.** Every backend subclasses `Storage::Adapter`
  and implements `write(key, data)`, `read(key)` and `delete(key)`.
  `Storage.for(name)` builds one from its environment settings. To add a
  backend, write a subclass and register it in `Storage::ADAPTERS`. Nothing
  else changes.
- **Metadata vs data.** The `blobs` table holds only metadata: id, size,
  SHA-256 checksum, the backend used, and timestamps. The bytes live in the
  backend. The database backend uses its own `blob_contents` table.
- **Backends never see client ids.** An id can be anything (`../../etc/passwd`,
  a 1 KB string, emoji), so each blob is stored under `SHA-256(id)`. That key is
  fixed-length and safe in file names and URLs. It is also what the unique index
  is on, because a Postgres index entry can't hold very long values (ids can be
  up to 1024 characters).
- **Each blob remembers its backend.** If an admin changes `STORAGE_BACKEND`,
  older blobs are still read from the backend they were written to.
- **Writes are all-or-nothing.** The metadata row and the backend write happen
  in one database transaction. If the backend fails, the row is rolled back, so
  there is never metadata pointing at missing data.
- **Reads are verified.** Data is checked against the stored SHA-256 before it
  is returned, so silent corruption becomes an error instead of bad bytes.
- **The S3 signer is checked against AWS's own examples.**
  `spec/services/storage/s3_signer_spec.rb` reproduces the signatures from the
  AWS Signature V4 documentation.

### Trade-offs and next steps

- Blobs are sent as Base64 JSON and held in memory, as the spec defines. Large
  files would need streaming uploads (e.g. S3 multipart).
- The backend write happens inside a database transaction. If the transaction
  itself failed to commit after a successful write, an orphan file or object
  would remain in the backend. A periodic cleanup job could remove those.
- S3 and FTP calls give up after a few seconds (5 s to connect, 10 s to
  read), so a stuck storage server can't tie up the API's few threads for long.
- The database backend uses a table in the app's database. It could move to a
  separate database with Rails' multiple-database support (`connects_to`)
  without changing the adapter interface.
- No delete or list endpoints, since the spec doesn't ask for them. Adapters
  already support `delete`.
