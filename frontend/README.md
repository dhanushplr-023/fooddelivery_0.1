# Foodie Express - Standalone Frontend

This folder contains the complete, standalone frontend for **Foodie Express**. It is decoupled from any backend server and is 100% ready for static hosting.

## 📂 Folder Structure

```
frontend/
├── index.html         # Main landing & ordering page
├── success.html       # Order confirmation page
├── css/
│   └── style.css      # Styling & responsive design
├── js/
│   └── script.js      # Interactive features & food preview logic
└── images/            # All food, avatar, logo and UI assets
```

## 🚀 How to Host / Run

### 1. Run Locally
- Simply double-click `index.html` or open it in any modern web browser (Chrome, Edge, Firefox).
- Or run a local lightweight server:
  ```bash
  npx serve .
  # or
  python -m http.server 8000
  ```

### 2. Host on AWS S3 (Static Website Hosting)
1. Create an **AWS S3 Bucket** (e.g. `foodie-express-frontend`).
2. Enable **Static Website Hosting** under Bucket Properties, setting Index Document to `index.html`.
3. Upload all files inside this `frontend/` folder to the root of your S3 bucket.
4. Set Bucket Policy for public read access (or connect with **AWS CloudFront** for SSL and global CDN delivery).

### 3. Host on GitHub Pages, Netlify, or Vercel
- **GitHub Pages**: Push this folder into a repo branch and enable GitHub Pages in repo Settings pointing to the root.
- **Vercel / Netlify**: Drag and drop this `frontend` folder into the Netlify or Vercel dashboard.
