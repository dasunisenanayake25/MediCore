pipeline {
    agent { label 'rootless-docker' }

    options {
        timestamps()
    }

    environment {
        DOCKERHUB_USER = 'dasuni25'
    }

    stages {
        stage('Checkout') {
            steps {
                git branch: 'main', url: 'https://github.com/dasunisenanayake25/MediCore.git'
            }
        }

        stage('CI - Build Docker Images') {
            steps {
                sh '''
                    whoami
                    docker context show
                    sed -i 's/80:80/8082:80/g' docker-compose.yml
                    docker compose build
                '''
            }
        }

        stage('Push 3 Images to Docker Hub') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'DOCKER_HUB',
                    usernameVariable: 'DOCKER_USER',
                    passwordVariable: 'DOCKER_PASS'
                )]) {
                    sh '''
                        echo "$DOCKER_PASS" | docker login -u "$DOCKER_USER" --password-stdin

                        docker tag medicore-frontend:latest $DOCKERHUB_USER/medicore-frontend:latest
                        docker push $DOCKERHUB_USER/medicore-frontend:latest

                        docker tag medicore-backend:latest $DOCKERHUB_USER/medicore-backend:latest
                        docker push $DOCKERHUB_USER/medicore-backend:latest

                        docker pull mongo:7
                        docker tag mongo:7 $DOCKERHUB_USER/medicore-db:latest
                        docker push $DOCKERHUB_USER/medicore-db:latest

                        docker logout
                    '''
                }
            }
        }

        stage('CD - Deploy Containers') {
            steps {
                sh '''
                    docker compose down --remove-orphans
                    docker compose up -d
                    docker compose ps
                '''
            }
        }
    }

    post {
        success {
            echo 'All 3 Docker images built, pushed to Docker Hub, and deployed!'
        }
    }
}
