# pd-node-listener

`pd-node-listener` is a small Node.js and Express service that demonstrates how to protect API endpoints with different authentication methods and how to receive structured request data from external systems.

The project currently exposes dedicated endpoints for:

- receiving folder-related data
- receiving image-related data
- protecting endpoints with Basic Authentication and JWT Authentication

This repository is useful as a starter project when you need a lightweight listener service that another server, integration service, or client application can call securely.

## Features

- Express-based HTTP API
- Environment-based configuration with `dotenv`
- Basic Authentication middleware
- JWT Authentication middleware
- Example JWT token creation script with 1 hour expiration
- JSON and URL-encoded request body support
- Simple endpoint responses for integration testing

## Project Structure

- `server.js` - starts the HTTP server
- `src/app.js` - configures middleware and registers routes
- `src/auths/basic-auth/basicAuth.js` - Basic Authentication middleware
- `src/auths/jwt-auth/jwtAuth.js` - JWT Authentication middleware
- `src/auths/jwt-auth/createToken.js` - helper script to generate a JWT token
- `src/routes/folder/folderRoute.js` - folder endpoint
- `src/routes/image/imageRoute.js` - image endpoint
- `.env` - environment variables for authentication secrets and credentials

## Requirements

Before running the project, make sure you have:

- Node.js installed
- npm installed

## Installation

Install dependencies from the project root:

```bash
npm install
```

## Environment Configuration

Create or update the `.env` file in the root of the project.

Example:

```env
BASIC_AUTH_USER=pdAdmin
BASIC_AUTH_PASS=1122aAaA
JWT_SECRET=MySuperSecretKey123!@#
PORT=3000
```

### Environment Variables

- `BASIC_AUTH_USER` - username used by the Basic Authentication middleware
- `BASIC_AUTH_PASS` - password used by the Basic Authentication middleware
- `JWT_SECRET` - secret used to sign and verify JWT tokens
- `PORT` - optional server port, defaults to `3000`

## Running the Server

Start the application with:

```bash
node server.js
```

When the server starts successfully, it listens on:

```text
http://localhost:3000
```

If `PORT` is set in `.env`, the service will use that value instead.

## Authentication Overview

This project uses different authentication mechanisms for different routes.

### 1. Basic Authentication

Basic Authentication is implemented in:

- `src/auths/basic-auth/basicAuth.js`

It validates the incoming username and password against the values stored in `.env`.

### 2. JWT Authentication

JWT Authentication is implemented in:

- `src/auths/jwt-auth/jwtAuth.js`

It expects the request to include an `Authorization` header in this format:

```text
Authorization: Bearer <your-jwt-token>
```

The token is verified using `JWT_SECRET` from `.env`.

## Current Route Protection

Based on the current `src/app.js` setup:

- `POST /api/folder` uses JWT Authentication
- `POST /api/image` uses Basic Authentication

## API Endpoints

### POST `/api/folder`

Receives folder information.

#### Authentication

- JWT required

#### Accepted input

The route currently reads the folder value from either:

- `req.body.Folder`
- `req.query.Folder`

#### Example JSON body

```json
{
  "Folder": {
	"name": "StudyFolder001",
	"path": "C:/data/studies/StudyFolder001"
  }
}
```

#### Example request with cURL

```bash
curl -X POST http://localhost:3000/api/folder ^
  -H "Content-Type: application/json" ^
  -H "Authorization: Bearer YOUR_JWT_TOKEN" ^
  -d "{\"Folder\":{\"name\":\"StudyFolder001\",\"path\":\"C:/data/studies/StudyFolder001\"}}"
```

#### Success response

```json
{
  "message": "The folder could be retrieved successfully.",
  "folder": {
	"name": "StudyFolder001",
	"path": "C:/data/studies/StudyFolder001"
  }
}
```

#### Error response

```json
{
  "message": "The folder could not be retrieved successfully."
}
```

### POST `/api/image`

Receives image-related DICOM tag information.

#### Authentication

- Basic Authentication required

#### Accepted input

The route currently reads the image payload from either:

- `req.body.DicomTagInfo`
- `req.query.DicomTagInfo`

#### Example JSON body

```json
{
  "DicomTagInfo": {
	"patientId": "P-10001",
	"studyInstanceUid": "1.2.840.10008.1.2.1",
	"modality": "CT"
  }
}
```

#### Example request with cURL

```bash
curl -X POST http://localhost:3000/api/image ^
  -H "Content-Type: application/json" ^
  -u pdAdmin:1122aAaA ^
  -d "{\"DicomTagInfo\":{\"patientId\":\"P-10001\",\"studyInstanceUid\":\"1.2.840.10008.1.2.1\",\"modality\":\"CT\"}}"
```

#### Success response

```json
{
  "message": "The dicomTagInfo could be retrieved successfully.",
  "dicomTagInfo": {
	"patientId": "P-10001",
	"studyInstanceUid": "1.2.840.10008.1.2.1",
	"modality": "CT"
  }
}
```

#### Error response

```json
{
  "message": "The dicomTagInfo could not be retrieved successfully."
}
```

## Creating a JWT Token

This project includes a token creation script:

- `src/auths/jwt-auth/createToken.js`

It signs a JWT using `JWT_SECRET` and creates a token that expires in 1 hour.

Run it with:

```bash
node src/auths/jwt-auth/createToken.js
```

The generated token will be printed to the console. You can then copy that token and use it in the `Authorization: Bearer <token>` header for JWT-protected routes.

## Testing With Postman

You can test the API with Postman as follows.

### Folder route with JWT

1. Set method to `POST`
2. Set URL to `http://localhost:3000/api/folder`
3. Add header:
   - `Content-Type: application/json`
   - `Authorization: Bearer <token>`
4. Add raw JSON body
5. Send request

### Image route with Basic Auth

1. Set method to `POST`
2. Set URL to `http://localhost:3000/api/image`
3. In the Authorization tab, choose `Basic Auth`
4. Enter username and password from `.env`
5. Add raw JSON body
6. Send request

## Typical Use Case

This service can be used when another server or system needs to push metadata into a protected Node.js endpoint.

Example scenarios:

- a medical imaging integration service sending DICOM-related metadata
- a backend process notifying a listener about newly created folders
- a secure internal API for passing image metadata between services

## Notes

- This project is currently focused on authentication and request receipt, not persistence.
- The routes return the received data in the response for easy validation and debugging.
- If you want to support file uploads, database storage, or real DICOM processing, those can be added on top of the current structure.

## Troubleshooting

### `401 Unauthorized`

Check the following:

- Basic Auth username and password match `.env`
- JWT token is valid and not expired
- `Authorization` header format is correct

### `500 JWT secret is not configured`

Make sure `JWT_SECRET` exists in `.env`.

### `400` response from route

Make sure the request body contains the expected property name:

- `Folder` for `/api/folder`
- `DicomTagInfo` for `/api/image`

## Future Improvements

Possible next improvements for this project:

- add a dedicated login endpoint for generating JWTs
- add validation for request payload structure
- add unit and integration tests
- add logging middleware
- add database persistence for received records
- support file upload endpoints for real image ingestion
