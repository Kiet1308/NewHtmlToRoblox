local HardHtmlTestHtml = [==[
<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Nebula - Nền tảng tương lai</title>
    <style>
        /* === RESET & VARIABLES === */
        :root {
            --bg-color: #0b0f19;
            --surface-color: #1a2235;
            --primary: #6366f1;
            --secondary: #ec4899;
            --accent: #14b8a6;
            --text-main: #f8fafc;
            --text-muted: #94a3b8;
        }

        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }

        body {
            /* Sử dụng System Fonts thay cho Google Fonts */
            font-family: system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
            background-color: var(--bg-color);
            color: var(--text-main);
            line-height: 1.6;
            overflow-x: hidden;
        }

        /* === TYPOGRAPHY & UTILITIES === */
        .gradient-text {
            background: linear-gradient(135deg, var(--primary), var(--secondary));
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
            background-clip: text;
        }

        .container {
            max-width: 1200px;
            margin: 0 auto;
            padding: 0 24px;
        }

        /* === NAVBAR === */
        header {
            position: fixed;
            top: 0;
            left: 0;
            width: 100%;
            padding: 20px 0;
            background: rgba(11, 15, 25, 0.8);
            backdrop-filter: blur(10px);
            -webkit-backdrop-filter: blur(10px);
            border-bottom: 1px solid rgba(255, 255, 255, 0.05);
            z-index: 1000;
        }

        .nav-container {
            display: flex;
            justify-content: space-between;
            align-items: center;
        }

        .logo {
            font-size: 1.5rem;
            font-weight: 800;
            letter-spacing: -0.5px;
            display: flex;
            align-items: center;
            gap: 8px;
            cursor: pointer;
        }

        .nav-links {
            display: flex;
            gap: 30px;
        }

        .nav-links a {
            color: var(--text-muted);
            text-decoration: none;
            font-weight: 500;
            transition: color 0.3s ease;
        }

        .nav-links a:hover {
            color: var(--text-main);
        }

        .btn {
            background: linear-gradient(135deg, var(--primary), var(--secondary));
            color: white;
            padding: 10px 24px;
            border-radius: 50px;
            text-decoration: none;
            font-weight: 600;
            border: none;
            cursor: pointer;
            transition: transform 0.3s ease, box-shadow 0.3s ease;
        }

        .btn:hover {
            transform: translateY(-2px);
            box-shadow: 0 10px 20px rgba(99, 102, 241, 0.3);
        }

        .btn-outline {
            background: transparent;
            border: 2px solid rgba(255, 255, 255, 0.2);
        }

        .btn-outline:hover {
            border-color: var(--text-main);
            box-shadow: none;
        }

        /* === HERO SECTION === */
        .hero {
            min-height: 100vh;
            display: flex;
            align-items: center;
            padding-top: 80px;
            position: relative;
        }

        /* Background Glow Effects */
        .hero::before, .hero::after {
            content: '';
            position: absolute;
            border-radius: 50%;
            filter: blur(100px);
            z-index: -1;
            animation: pulse 8s infinite alternate;
        }

        .hero::before {
            top: 20%;
            left: -10%;
            width: 400px;
            height: 400px;
            background: rgba(99, 102, 241, 0.2);
        }

        .hero::after {
            bottom: 10%;
            right: -10%;
            width: 500px;
            height: 500px;
            background: rgba(236, 72, 153, 0.15);
            animation-delay: 4s;
        }

        .hero-content {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 60px;
            align-items: center;
        }

        .hero-text h1 {
            font-size: 4rem;
            line-height: 1.1;
            margin-bottom: 24px;
            letter-spacing: -1px;
        }

        .hero-text p {
            font-size: 1.25rem;
            color: var(--text-muted);
            margin-bottom: 40px;
            max-width: 500px;
        }

        .hero-buttons {
            display: flex;
            gap: 16px;
        }

        /* Hero Graphic (CSS Art) */
        .hero-visual {
            position: relative;
            height: 500px;
            display: flex;
            justify-content: center;
            align-items: center;
        }

        .css-cube {
            width: 200px;
            height: 200px;
            background: linear-gradient(135deg, rgba(255,255,255,0.1), rgba(255,255,255,0));
            backdrop-filter: blur(20px);
            -webkit-backdrop-filter: blur(20px);
            border: 1px solid rgba(255,255,255,0.2);
            border-radius: 30px;
            position: relative;
            animation: float 6s ease-in-out infinite;
            display: flex;
            justify-content: center;
            align-items: center;
            font-size: 5rem;
            box-shadow: 0 20px 40px rgba(0,0,0,0.4), inset 0 0 0 1px rgba(255,255,255,0.1);
            z-index: 2;
        }

        .orbit-ring {
            position: absolute;
            width: 350px;
            height: 350px;
            border: 2px dashed rgba(255,255,255,0.1);
            border-radius: 50%;
            animation: spin 20s linear infinite;
        }

        .orbit-ring::before {
            content: '✨';
            position: absolute;
            top: -15px;
            left: 50%;
            font-size: 1.5rem;
        }

        .orbit-ring.small {
            width: 250px;
            height: 250px;
            animation-direction: reverse;
            animation-duration: 15s;
            border-style: dotted;
        }

        .orbit-ring.small::before {
            content: '🚀';
            top: 50%;
            left: -15px;
        }

        /* === FEATURES SECTION === */
        .features {
            padding: 100px 0;
            position: relative;
        }

        .section-title {
            text-align: center;
            margin-bottom: 60px;
        }

        .section-title h2 {
            font-size: 2.5rem;
            margin-bottom: 16px;
        }

        .section-title p {
            color: var(--text-muted);
            font-size: 1.1rem;
        }

        .features-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
            gap: 30px;
        }

        .feature-card {
            background: var(--surface-color);
            padding: 40px 30px;
            border-radius: 24px;
            border: 1px solid rgba(255, 255, 255, 0.05);
            transition: all 0.4s cubic-bezier(0.175, 0.885, 0.32, 1.275);
            position: relative;
            overflow: hidden;
        }

        .feature-card::before {
            content: '';
            position: absolute;
            top: 0; left: 0; width: 100%; height: 4px;
            background: linear-gradient(90deg, var(--primary), var(--secondary));
            transform: scaleX(0);
            transform-origin: left;
            transition: transform 0.4s ease;
        }

        .feature-card:hover {
            transform: translateY(-10px);
            background: #232d42;
            box-shadow: 0 20px 40px rgba(0, 0, 0, 0.3);
        }

        .feature-card:hover::before {
            transform: scaleX(1);
        }

        .feature-icon {
            font-size: 3rem;
            margin-bottom: 24px;
            display: inline-block;
            background: rgba(255,255,255,0.05);
            width: 70px;
            height: 70px;
            line-height: 70px;
            text-align: center;
            border-radius: 16px;
        }

        .feature-card h3 {
            font-size: 1.5rem;
            margin-bottom: 12px;
        }

        .feature-card p {
            color: var(--text-muted);
        }

        /* === BANNER SECTION === */
        .banner {
            margin: 100px 0;
            padding: 80px 40px;
            background: linear-gradient(135deg, rgba(99, 102, 241, 0.1), rgba(236, 72, 153, 0.1));
            border-radius: 30px;
            text-align: center;
            border: 1px solid rgba(255,255,255,0.1);
            position: relative;
            overflow: hidden;
        }

        .banner h2 {
            font-size: 3rem;
            margin-bottom: 24px;
            position: relative;
            z-index: 1;
        }

        /* === FOOTER === */
        footer {
            border-top: 1px solid rgba(255, 255, 255, 0.05);
            padding: 40px 0;
            text-align: center;
            color: var(--text-muted);
        }

        /* === ANIMATIONS === */
        @keyframes float {
            0%, 100% { transform: translateY(0) rotate(0deg); }
            50% { transform: translateY(-20px) rotate(5deg); }
        }

        @keyframes spin {
            100% { transform: rotate(360deg); }
        }

        @keyframes pulse {
            0% { opacity: 0.5; transform: scale(1); }
            100% { opacity: 0.8; transform: scale(1.1); }
        }

        /* === RESPONSIVE === */
        @media (max-width: 768px) {
            .nav-links { display: none; }
            .hero-content { grid-template-columns: 1fr; text-align: center; }
            .hero-text h1 { font-size: 2.8rem; }
            .hero-text p { margin: 0 auto 40px; }
            .hero-buttons { justify-content: center; flex-direction: column; }
            .hero-visual { height: 350px; }
            .banner h2 { font-size: 2rem; }
        }
    </style>
</head>
<body>

    <!-- Header -->
    <header>
        <div class="container nav-container">
            <div class="logo">
                <span style="font-size: 1.8rem;">🌌</span> Nebula
            </div>
            <nav class="nav-links">
                <a href="#home">Trang chủ</a>
                <a href="#features">Tính năng</a>
                <a href="#pricing">Bảng giá</a>
            </nav>
            <a href="#" class="btn" style="padding: 8px 20px;">Đăng nhập</a>
        </div>
    </header>

    <!-- Hero Section -->
    <main>
        <section id="home" class="hero container">
            <div class="hero-content">
                <div class="hero-text">
                    <h1>Định hình lại <br><span class="gradient-text">Tương Lai Số</span></h1>
                    <p>Khám phá nền tảng sáng tạo không giới hạn. Nhanh hơn, bảo mật hơn và hoàn toàn đột phá cho doanh nghiệp của bạn.</p>
                    <div class="hero-buttons">
                        <a href="#" class="btn">Bắt đầu miễn phí</a>
                        <a href="#" class="btn btn-outline">Tìm hiểu thêm</a>
                    </div>
                </div>
                
                <!-- Graphic tạo bằng CSS thuần, không dùng ảnh -->
                <div class="hero-visual">
                    <div class="orbit-ring"></div>
                    <div class="orbit-ring small"></div>
                    <div class="css-cube">
                        💎
                    </div>
                </div>
            </div>
        </section>

        <!-- Features Section -->
        <section id="features" class="features container">
            <div class="section-title">
                <h2>Khả năng <span class="gradient-text">Vượt Trội</span></h2>
                <p>Tất cả công cụ bạn cần được tích hợp trong một hệ sinh thái duy nhất.</p>
            </div>
            <div class="features-grid">
                <!-- Card 1 -->
                <div class="feature-card">
                    <div class="feature-icon">⚡️</div>
                    <h3>Tốc độ ánh sáng</h3>
                    <p>Kiến trúc tối ưu hóa giúp hệ thống phản hồi trong tích tắc, không độ trễ, không chờ đợi.</p>
                </div>
                <!-- Card 2 -->
                <div class="feature-card">
                    <div class="feature-icon">🛡️</div>
                    <h3>Bảo mật tối đa</h3>
                    <p>Mã hóa dữ liệu cấp quân sự đảm bảo thông tin của bạn luôn an toàn trước mọi rủi ro.</p>
                </div>
                <!-- Card 3 -->
                <div class="feature-card">
                    <div class="feature-icon">🤖</div>
                    <h3>AI Tích hợp</h3>
                    <p>Tự động hóa luồng công việc của bạn bằng trí tuệ nhân tạo thông minh thế hệ mới.</p>
                </div>
                <!-- Card 4 -->
                <div class="feature-card">
                    <div class="feature-icon">🌍</div>
                    <h3>Kết nối toàn cầu</h3>
                    <p>Triển khai ứng dụng của bạn trên các server phủ sóng khắp thế giới chỉ với 1 cú click.</p>
                </div>
                <!-- Card 5 -->
                <div class="feature-card">
                    <div class="feature-icon">🎨</div>
                    <h3>Tùy biến cao</h3>
                    <p>Giao diện linh hoạt, cho phép bạn thiết kế và điều chỉnh theo phong cách riêng.</p>
                </div>
                <!-- Card 6 -->
                <div class="feature-card">
                    <div class="feature-icon">📈</div>
                    <h3>Phân tích dữ liệu</h3>
                    <p>Báo cáo trực quan, số liệu chi tiết giúp bạn đưa ra quyết định kinh doanh chính xác.</p>
                </div>
            </div>
        </section>

        <!-- Banner CTA -->
        <section class="container">
            <div class="banner">
                <h2>Sẵn sàng bước vào kỷ nguyên mới?</h2>
                <p style="color: var(--text-muted); margin-bottom: 30px; font-size: 1.2rem;">Tham gia cùng hơn 10,000+ doanh nghiệp đã sử dụng Nebula.</p>
                <a href="#" class="btn" style="font-size: 1.1rem; padding: 15px 40px;">Đăng ký ngay hôm nay 🚀</a>
            </div>
        </section>
    </main>

    <!-- Footer -->
    <footer>
        <div class="container">
            <p>🌌 Nebula © 2024. Được thiết kế hoàn toàn bằng HTML & CSS thuần.</p>
        </div>
    </footer>

</body>
</html>
]==]

return HardHtmlTestHtml